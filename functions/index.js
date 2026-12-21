'use strict';

/**
 * PIXEL BLADES — trusted stats backend.
 *
 * The Flutter client never writes profile statistics (`matchesPlayed`,
 * `matchesWon`, `matchesLost`). Security rules forbid it. Instead:
 *
 *  1. `onOnlineMatchFinished` reacts to `matches/{matchId}` transitioning to
 *     `status == 'finished'` (one event per completed round) and applies one
 *     win/loss/draw to both participants.
 *  2. `onOfflineReportCreated` reacts to `matchReports/{reportId}` created by
 *     the offline arena and applies the reported result to its owner.
 *
 * Both functions are idempotent: every processed event first writes a
 * `statLedger/{key}` document in the same Firestore transaction as the stat
 * increments, so event redelivery or duplicate triggers can never count a
 * match twice. Each ledger entry records the date, level, characters, reason
 * and result of the match for auditing.
 */

const { initializeApp } = require('firebase-admin/app');
const {
  FieldValue,
  Timestamp,
  getFirestore,
} = require('firebase-admin/firestore');
const {
  onDocumentCreated,
  onDocumentUpdated,
} = require('firebase-functions/v2/firestore');
const logger = require('firebase-functions/logger');

initializeApp();
const db = getFirestore();

const CHARACTERS = new Set(['knight', 'skeleton', 'warrior']);
const LEVELS = new Set(['level1', 'level2']);
const DIFFICULTIES = new Set(['easy', 'medium', 'hard']);
const ONLINE_FINISH_REASONS = new Set([
  'ko',
  'draw',
  'opponent_left',
  'opponent_disconnected',
]);

function asCount(value) {
  return Number.isInteger(value) && value >= 0 ? value : 0;
}

function asDate(value) {
  if (value instanceof Timestamp) return value.toDate();
  if (value instanceof Date) return value;
  if (value && typeof value.toDate === 'function') return value.toDate();
  return null;
}

function normalizeCharacter(value) {
  return CHARACTERS.has(value) ? value : 'unknown';
}

/**
 * Adds `played`, `won` and `lost` deltas to a profile inside a transaction.
 * Missing profile documents are skipped (auth accounts always have one, but a
 * partially failed registration must not block the ledger).
 */
function applyStats(tx, snap, deltas, context) {
  if (!snap.exists) {
    logger.warn('Profile missing while applying stats', {
      ...context,
      uid: snap.id,
    });
    return;
  }
  const data = snap.data() || {};
  tx.update(snap.ref, {
    matchesPlayed: asCount(data.matchesPlayed) + deltas.played,
    matchesWon: asCount(data.matchesWon) + deltas.won,
    matchesLost: asCount(data.matchesLost) + deltas.lost,
  });
}

// ---------------------------------------------------------------------------
// Online matches: one event per finished round
// ---------------------------------------------------------------------------

exports.onOnlineMatchFinished = onDocumentUpdated(
  'matches/{matchId}',
  async (event) => {
    const before = event.data && event.data.before && event.data.before.data();
    const after = event.data && event.data.after && event.data.after.data();
    if (!before || !after) return;

    // Only the transition into `finished` counts. A rematch resets the doc to
    // `ready`; the following finish is a new event with a new round number.
    if (after.status !== 'finished') return;

    const matchId = event.params.matchId;
    const round =
      Number.isInteger(after.round) && after.round >= 1 ? after.round : 1;
    const playerUids = Array.isArray(after.playerUids) ? after.playerUids : [];
    if (
      playerUids.length !== 2 ||
      typeof playerUids[0] !== 'string' ||
      typeof playerUids[1] !== 'string' ||
      playerUids[0] === playerUids[1]
    ) {
      logger.error('Ignoring finished match with invalid playerUids', {
        matchId,
        round,
        playerUids,
      });
      return;
    }

    const [hostUid, guestUid] = playerUids;
    const reason = after.finishReason;
    if (!ONLINE_FINISH_REASONS.has(reason)) {
      logger.error('Ignoring finished match with invalid finishReason', {
        matchId,
        round,
        reason,
      });
      return;
    }

    const winnerUid = after.winnerUid == null ? null : after.winnerUid;
    const loserUid = after.loserUid == null ? null : after.loserUid;
    const isDraw = reason === 'draw';

    if (isDraw) {
      if (winnerUid !== null || loserUid !== null) {
        logger.error('Ignoring draw with winner/loser set', {
          matchId,
          round,
          winnerUid,
          loserUid,
        });
        return;
      }
    } else {
      const validPair =
        (winnerUid === hostUid && loserUid === guestUid) ||
        (winnerUid === guestUid && loserUid === hostUid);
      if (!validPair) {
        logger.error('Ignoring finished match with invalid winner/loser', {
          matchId,
          round,
          winnerUid,
          loserUid,
        });
        return;
      }
    }

    const players = after.players && typeof after.players === 'object'
      ? after.players
      : {};
    const characters = {
      [hostUid]: normalizeCharacter(
        players[hostUid] && players[hostUid].characterId,
      ),
      [guestUid]: normalizeCharacter(
        players[guestUid] && players[guestUid].characterId,
      ),
    };
    const levelId = LEVELS.has(after.levelId) ? after.levelId : 'unknown';
    const finishedAt = asDate(after.finishedAt) || new Date();
    const ledgerRef = db
      .collection('statLedger')
      .doc(`match_${matchId}_r${round}`);

    await db.runTransaction(async (tx) => {
      const ledger = await tx.get(ledgerRef);
      if (ledger.exists) {
        logger.info('Online match already recorded', {
          matchId,
          round,
          ledger: ledgerRef.id,
        });
        return;
      }

      const hostRef = db.collection('users').doc(hostUid);
      const guestRef = db.collection('users').doc(guestUid);
      // Keep reads sequential: Firestore transactions require every read to
      // finish before the first write is issued.
      const hostSnap = await tx.get(hostRef);
      const guestSnap = await tx.get(guestRef);

      let hostDeltas;
      let guestDeltas;
      let result;
      if (isDraw) {
        hostDeltas = { played: 1, won: 0, lost: 0 };
        guestDeltas = { played: 1, won: 0, lost: 0 };
        result = 'draw';
      } else if (winnerUid === hostUid) {
        hostDeltas = { played: 1, won: 1, lost: 0 };
        guestDeltas = { played: 1, won: 0, lost: 1 };
        result = { winnerUid, loserUid };
      } else {
        hostDeltas = { played: 1, won: 0, lost: 1 };
        guestDeltas = { played: 1, won: 1, lost: 0 };
        result = { winnerUid, loserUid };
      }

      applyStats(tx, hostSnap, hostDeltas, { matchId, round });
      applyStats(tx, guestSnap, guestDeltas, { matchId, round });

      tx.set(ledgerRef, {
        type: 'online_match',
        matchId,
        round,
        mode: 'online',
        levelId,
        finishReason: reason,
        result,
        winnerUid,
        loserUid,
        playerUids: [hostUid, guestUid],
        characters,
        date: Timestamp.fromDate(finishedAt),
        recordedAt: FieldValue.serverTimestamp(),
      });
    });

    logger.info('Recorded online match result', {
      matchId,
      round,
      levelId,
      reason,
    });
  },
);

// ---------------------------------------------------------------------------
// Offline match reports: one report per finished offline round
// ---------------------------------------------------------------------------

function validateOfflineReport(data) {
  if (data.mode !== 'offline') return 'mode must be offline';
  if (typeof data.reporterUid !== 'string' || data.reporterUid.length === 0) {
    return 'missing reporterUid';
  }
  if (data.playerUid !== data.reporterUid) return 'playerUid must match reporterUid';
  if (!['win', 'loss', 'draw'].includes(data.result)) return 'invalid result';
  if (!DIFFICULTIES.has(data.difficulty)) return 'invalid difficulty';
  if (!CHARACTERS.has(data.playerCharacter)) return 'invalid playerCharacter';
  if (!CHARACTERS.has(data.opponentCharacter)) return 'invalid opponentCharacter';
  if (!LEVELS.has(data.levelId)) return 'invalid levelId';
  if (data.processed !== false) return 'report must start unprocessed';
  return null;
}

exports.onOfflineReportCreated = onDocumentCreated(
  'matchReports/{reportId}',
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const reportId = event.params.reportId;
    const data = snap.data() || {};
    const reportRef = snap.ref;

    const invalid = validateOfflineReport(data);
    if (invalid) {
      logger.warn('Rejecting invalid offline report', { reportId, invalid });
      // Mark it processed so it is visibly rejected instead of retried forever.
      await reportRef
        .update({
          processed: true,
          rejected: true,
          rejectReason: invalid,
          processedAt: FieldValue.serverTimestamp(),
        })
        .catch((error) => {
          logger.error('Could not mark invalid report', { reportId, error });
        });
      return;
    }

    const uid = data.reporterUid;
    const result = data.result;
    const createdAt = asDate(data.createdAt) || new Date();
    const ledgerRef = db.collection('statLedger').doc(`report_${reportId}`);
    const userRef = db.collection('users').doc(uid);

    await db.runTransaction(async (tx) => {
      const ledger = await tx.get(ledgerRef);
      if (ledger.exists) {
        logger.info('Offline report already applied', { reportId });
        return;
      }

      const userSnap = await tx.get(userRef);
      const deltas = {
        played: 1,
        won: result === 'win' ? 1 : 0,
        lost: result === 'loss' ? 1 : 0,
      };
      applyStats(tx, userSnap, deltas, { reportId });

      tx.update(reportRef, {
        processed: true,
        processedAt: FieldValue.serverTimestamp(),
      });
      tx.set(ledgerRef, {
        type: 'offline_report',
        reportId,
        mode: 'offline',
        uid,
        result,
        difficulty: data.difficulty,
        levelId: data.levelId,
        characters: {
          player: data.playerCharacter,
          opponent: data.opponentCharacter,
        },
        date: Timestamp.fromDate(createdAt),
        recordedAt: FieldValue.serverTimestamp(),
      });
    });

    logger.info('Recorded offline match report', {
      reportId,
      uid,
      result,
      difficulty: data.difficulty,
      levelId: data.levelId,
    });
  },
);
