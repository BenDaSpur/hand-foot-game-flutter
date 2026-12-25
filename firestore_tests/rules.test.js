import { after, before, beforeEach, describe, it } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const HOST = 'host-uid';
const GUEST = 'guest-uid';
const THIRD = 'third-uid';
const STRANGER = 'stranger-uid';

const EVENT_COLLECTIONS = [
  'bot_decisions',
  'game_events',
  'performance_metrics',
  'turn_summaries',
  'decision_outcomes',
];
const ANALYTICS_COLLECTIONS = ['game_sessions', ...EVENT_COLLECTIONS];

let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const signedOut = () => env.unauthenticatedContext().firestore();
const player = (id, name = id) => ({ id, name, type: 'human' });
const minutesAgo = (minutes) =>
  Timestamp.fromMillis(Date.now() - minutes * 60 * 1000);

// Writes a document without going through the rules.
const seed = (path, data) =>
  env.withSecurityRulesDisabled((context) =>
    setDoc(doc(context.firestore(), path), data),
  );

const lobby = (players = [player(HOST)], overrides = {}) => ({
  hostId: HOST,
  maxPlayers: 3,
  status: 'waiting',
  createdAt: minutesAgo(1),
  players,
  gameState: null,
  ...overrides,
});
const playing = (overrides = {}) =>
  lobby([player(HOST), player(GUEST)], {
    status: 'playing',
    gameState: { turn: 0 },
    ...overrides,
  });

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-hand-foot',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});
beforeEach(() => env.clearFirestore());
after(() => env.cleanup());

describe('analytics', () => {
  for (const name of ANALYTICS_COLLECTIONS) {
    it(`${name}: signed-in clients can create but not read or delete`, async () => {
      await assertSucceeds(addDoc(collection(as(HOST), name), { a: 1 }));

      await seed(`${name}/existing`, { a: 1 });
      await assertFails(getDoc(doc(as(HOST), name, 'existing')));
      await assertFails(getDocs(collection(as(HOST), name)));
      await assertFails(deleteDoc(doc(as(HOST), name, 'existing')));
    });

    it(`${name}: signed-out clients are denied`, async () => {
      await assertFails(addDoc(collection(signedOut(), name), { a: 1 }));
    });
  }

  for (const name of EVENT_COLLECTIONS) {
    it(`${name}: existing documents cannot be changed`, async () => {
      await seed(`${name}/existing`, { a: 1 });
      await assertFails(updateDoc(doc(as(HOST), name, 'existing'), { a: 2 }));
      await assertFails(setDoc(doc(as(HOST), name, 'existing'), { a: 2 }));
    });
  }

  it('accepts a batch spanning every event collection', async () => {
    const db = as(HOST);
    const batch = writeBatch(db);
    for (const name of EVENT_COLLECTIONS) {
      batch.set(doc(collection(db, name)), {
        sessionId: 's1',
        timestamp: serverTimestamp(),
      });
    }
    await assertSucceeds(batch.commit());
  });

  it('game_sessions: heartbeat and end updates are allowed', async () => {
    const session = doc(as(HOST), 'game_sessions/s1');
    await assertSucceeds(
      setDoc(session, {
        sessionId: 's1',
        startTime: serverTimestamp(),
        isActive: true,
      }),
    );
    await assertSucceeds(updateDoc(session, { lastActivity: serverTimestamp() }));
    await assertSucceeds(
      updateDoc(session, { isActive: false, endTime: serverTimestamp() }),
    );
    await assertFails(
      updateDoc(doc(signedOut(), 'game_sessions/s1'), { isActive: true }),
    );
  });

  it('game_sessions: an update cannot move a document to another session', async () => {
    await seed('game_sessions/s1', { sessionId: 's1' });
    await assertFails(
      updateDoc(doc(as(HOST), 'game_sessions/s1'), { sessionId: 's2' }),
    );
  });
});

describe('userLimits', () => {
  it('is only available to its owner', async () => {
    const limits = { gameCreations: [Timestamp.now()] };
    await assertSucceeds(setDoc(doc(as(HOST), 'userLimits', HOST), limits));
    await assertSucceeds(getDoc(doc(as(HOST), 'userLimits', HOST)));
    await assertFails(getDoc(doc(as(GUEST), 'userLimits', HOST)));
    await assertFails(setDoc(doc(as(GUEST), 'userLimits', HOST), limits));
    await assertFails(getDoc(doc(signedOut(), 'userLimits', HOST)));
  });
});

describe('games', () => {
  const game = (uid) => doc(as(uid), 'games/ABC123');
  const seedGame = (data) => seed('games/ABC123', data);

  it('host creates a game', async () => {
    await assertSucceeds(
      setDoc(game(HOST), { ...lobby(), createdAt: serverTimestamp() }),
    );
  });

  it('nobody creates a game for someone else', async () => {
    await assertFails(setDoc(game(STRANGER), lobby()));
    await assertFails(setDoc(doc(signedOut(), 'games/ABC123'), lobby()));
  });

  it('signed-in clients can look up a game', async () => {
    await seedGame(lobby());
    await assertSucceeds(getDoc(game(GUEST)));
    await assertSucceeds(getDoc(doc(as(GUEST), 'games/NOGAME')));
    await assertFails(getDoc(doc(signedOut(), 'games/ABC123')));
  });

  it('a guest joins a waiting lobby', async () => {
    await seedGame(lobby());
    await assertSucceeds(
      updateDoc(game(GUEST), { players: [player(HOST), player(GUEST)] }),
    );
  });

  it('the sixth seat can be filled, used and left', async () => {
    const five = [HOST, 'p2', 'p3', 'p4', 'p5'].map((id) => player(id));
    await seedGame(lobby(five, { maxPlayers: 6 }));
    await assertSucceeds(
      updateDoc(game(GUEST), { players: [...five, player(GUEST)] }),
    );
    await assertSucceeds(
      updateDoc(game(HOST), { status: 'playing', gameState: { turn: 0 } }),
    );
    await assertSucceeds(updateDoc(game(GUEST), { gameState: { turn: 1 } }));
    await assertSucceeds(
      updateDoc(game(GUEST), { players: five, gameState: { turn: 2 } }),
    );
  });

  it('a guest cannot join a started or full game', async () => {
    await seedGame(playing());
    const withThird = [player(HOST), player(GUEST), player(THIRD)];
    await assertFails(updateDoc(game(THIRD), { players: withThird }));

    await seedGame(lobby([player(HOST), player(GUEST)], { maxPlayers: 2 }));
    await assertFails(updateDoc(game(THIRD), { players: withThird }));
  });

  it('a joining guest cannot replace another player', async () => {
    await seedGame(lobby([player(HOST), player(GUEST)]));
    await assertFails(
      updateDoc(game(THIRD), {
        players: [player(HOST), player(THIRD), player(STRANGER)],
      }),
    );
  });

  it('a guest rejoins under a new name', async () => {
    await seedGame(lobby([player(HOST), player(GUEST)]));
    await assertSucceeds(
      updateDoc(game(GUEST), {
        players: [player(HOST), player(GUEST, 'New name')],
      }),
    );
  });

  it('only the host starts the game', async () => {
    await seedGame(lobby([player(HOST), player(GUEST)]));
    const start = { status: 'playing', gameState: { turn: 0 } };
    await assertFails(updateDoc(game(GUEST), start));
    await assertSucceeds(updateDoc(game(HOST), start));
  });

  it('every player syncs turns, strangers cannot', async () => {
    await seedGame(playing());
    const sync = (turn) => ({
      gameState: { turn },
      lastUpdated: serverTimestamp(),
    });
    await assertSucceeds(updateDoc(game(HOST), sync(1)));
    await assertSucceeds(updateDoc(game(GUEST), sync(2)));
    await assertFails(updateDoc(game(STRANGER), sync(3)));
  });

  it('a guest finishes the game and later syncs still work', async () => {
    await seedGame(playing());
    await assertSucceeds(
      updateDoc(game(GUEST), {
        gameState: { turn: 9 },
        lastUpdated: serverTimestamp(),
        status: 'finished',
        completedAt: serverTimestamp(),
        cleanupAt: Timestamp.fromMillis(Date.now() + 60_000),
      }),
    );
    await assertSucceeds(
      updateDoc(game(HOST), {
        gameState: { turn: 9 },
        lastUpdated: serverTimestamp(),
      }),
    );
  });

  it('a guest leaves the lobby or a running game', async () => {
    await seedGame(lobby([player(HOST), player(GUEST)]));
    await assertSucceeds(updateDoc(game(GUEST), { players: [player(HOST)] }));

    await seedGame(playing());
    await assertSucceeds(
      updateDoc(game(GUEST), {
        players: [player(HOST)],
        gameState: { turn: 1 },
      }),
    );
  });

  it('only the host cancels', async () => {
    const cancel = {
      status: 'cancelled',
      endedAt: serverTimestamp(),
      completedAt: serverTimestamp(),
      cleanupAt: Timestamp.fromMillis(Date.now() + 60_000),
      endReason: 'host_left',
    };
    for (const data of [lobby([player(HOST), player(GUEST)]), playing()]) {
      await seedGame(data);
      await assertFails(updateDoc(game(GUEST), cancel));
      await assertSucceeds(updateDoc(game(HOST), cancel));
    }
  });

  it('the host seat and player limit cannot be changed', async () => {
    await seedGame(playing());
    await assertFails(updateDoc(game(GUEST), { hostId: GUEST }));
    await assertFails(updateDoc(game(HOST), { maxPlayers: 6 }));
  });

  it('others may delete only games that are due for cleanup', async () => {
    await seedGame(playing());
    await assertFails(deleteDoc(game(GUEST)));
    await assertSucceeds(deleteDoc(game(HOST)));

    await seedGame(lobby([player(HOST)], { createdAt: minutesAgo(31) }));
    await assertSucceeds(deleteDoc(game(STRANGER)));

    await seedGame(
      playing({ status: 'finished', completedAt: minutesAgo(61) }),
    );
    await assertSucceeds(deleteDoc(game(STRANGER)));
  });
});
