// Security-rules tests for the Conversation & Messaging module.
// Runs against the local Firestore emulator (project "demo-ishara", never a
// real project). Every write mirrors what lib/messaging/*_repository.dart
// sends, using three registered accounts (alice, bob, carol) and a guest.
//
//   npm install && npm test

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test, before, after } from 'node:test';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, setDoc, getDoc, updateDoc, deleteDoc, writeBatch, collection, query,
  where, getDocs, orderBy, limit, serverTimestamp, increment, arrayUnion,
  deleteField, runTransaction,
} from 'firebase/firestore';

const pairId = (a, b) => (a < b ? `${a}_${b}` : `${b}_${a}`);
let env;
const db = (uid) =>
  env.authenticatedContext(uid, { firebase: { sign_in_provider: 'password' } }).firestore();
const guestDb = () =>
  env.authenticatedContext('guest', { firebase: { sign_in_provider: 'anonymous' } }).firestore();

before(async () => {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':');
  env = await initializeTestEnvironment({
    projectId: 'demo-ishara',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8'), host, port: Number(port) },
  });
  await env.clearFirestore();
});
after(async () => env?.cleanup());

// Same transaction as SocialRepository.saveMyProfile (first-time create).
async function createProfile(uid, name, username) {
  const f = db(uid);
  await runTransaction(f, async (tx) => {
    const p = doc(f, 'profiles', uid);
    const u = doc(f, 'usernames', username);
    await tx.get(p);
    await tx.get(u);
    tx.set(u, { uid });
    tx.set(p, {
      uid, name, nameLower: name.toLowerCase(), username, usernameLower: username,
      bio: '', photoUrl: '', online: true, lastSeen: serverTimestamp(),
      createdAt: serverTimestamp(),
    });
  });
}

// Same batch as ChatRepository.sendMessage.
function sendBatch(f, me, other, text, extra = {}) {
  const convId = pairId(me, other);
  const msgRef = doc(collection(f, 'conversations', convId, 'messages'));
  const b = writeBatch(f);
  b.set(msgRef, {
    senderId: me, text, createdAt: serverTimestamp(), source: extra.source ?? 'text',
    replyTo: extra.replyTo ?? null, deleted: false, deletedFor: [],
  });
  b.update(doc(f, 'conversations', convId), {
    lastMessage: {
      text, senderId: me, createdAt: serverTimestamp(), source: extra.source ?? 'text',
      deleted: false, messageId: msgRef.id,
    },
    updatedAt: serverTimestamp(),
    [`unread.${other}`]: increment(1),
    [`typing.${me}`]: deleteField(),
  });
  return { commit: () => b.commit(), msgRef };
}

function newConversation(f, a, b) {
  const ids = [a, b].sort();
  return setDoc(doc(f, 'conversations', pairId(a, b)), {
    participants: ids, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    lastMessage: null, unread: { [ids[0]]: 0, [ids[1]]: 0 },
    typing: {}, readAt: {}, deliveredAt: {}, clearedAt: {},
  });
}

const request = (f, me, other) =>
  setDoc(doc(f, 'connections', pairId(me, other)), {
    users: [me, other], requesterId: me, recipientId: other, status: 'pending',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });

const accept = (f, me, other) =>
  updateDoc(doc(f, 'connections', pairId(me, other)), {
    status: 'accepted', updatedAt: serverTimestamp(),
  });

test('profiles: create with unique username; guests excluded', async () => {
  await assertSucceeds(createProfile('alice', 'Alice Khan', 'alice'));
  await assertSucceeds(createProfile('bob', 'Bob Ali', 'bob_ali'));
  await assertSucceeds(createProfile('carol', 'Carol', 'carol'));
  // carol can't steal alice's username
  const cf = db('carol');
  await assertFails(runTransaction(cf, async (tx) => {
    const f = cf;
    tx.update(doc(f, 'profiles', 'carol'), {
      uid: 'carol', name: 'Carol', nameLower: 'carol', username: 'alice', usernameLower: 'alice',
      bio: '', photoUrl: '', online: true, lastSeen: serverTimestamp(),
    });
  }));
  // can't write someone else's profile
  await assertFails(updateDoc(doc(db('carol'), 'profiles', 'alice'), { bio: 'hacked' }));
  // guests can't discover anyone
  await assertFails(getDoc(doc(guestDb(), 'profiles', 'alice')));
  // private users/{uid} stays private
  await assertFails(getDoc(doc(db('bob'), 'users', 'alice')));
});

test('discovery: prefix search by username and name', async () => {
  const f = db('bob');
  const byUser = await getDocs(query(collection(f, 'profiles'),
    where('usernameLower', '>=', 'ali'), where('usernameLower', '<=', 'ali'), limit(20)));
  assert(byUser.docs.map((d) => d.id).includes('alice'), 'username search');
  const byName = await getDocs(query(collection(f, 'profiles'),
    where('nameLower', '>=', 'bob'), where('nameLower', '<=', 'bob'), limit(20)));
  assert(byName.docs.map((d) => d.id).includes('bob'), 'name search');
  await assertSucceeds(getDocs(query(collection(f, 'profiles'), orderBy('createdAt', 'desc'), limit(40))));
});

test('presence: owner can update online/lastSeen only for self', async () => {
  await assertSucceeds(updateDoc(doc(db('alice'), 'profiles', 'alice'),
    { online: false, lastSeen: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('bob'), 'profiles', 'alice'),
    { online: true, lastSeen: serverTimestamp() }));
});

test('follows: follow/unfollow, no self-follow, no forged ids, remove follower', async () => {
  const a = db('alice');
  await assertFails(setDoc(doc(a, 'follows', 'alice_alice'),
    { followerId: 'alice', followeeId: 'alice', createdAt: serverTimestamp() }));
  await assertFails(setDoc(doc(a, 'follows', 'bob_carol'),
    { followerId: 'bob', followeeId: 'carol', createdAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(a, 'follows', 'alice_bob'),
    { followerId: 'alice', followeeId: 'bob', createdAt: serverTimestamp() }));
  const followers = await getDocs(query(collection(db('bob'), 'follows'), where('followeeId', '==', 'bob')));
  assert.equal(followers.size, 1);
  // bob removes alice as a follower; alice re-follows; alice unfollows
  await assertSucceeds(deleteDoc(doc(db('bob'), 'follows', 'alice_bob')));
  await assertSucceeds(setDoc(doc(a, 'follows', 'alice_bob'),
    { followerId: 'alice', followeeId: 'bob', createdAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(db('carol'), 'follows', 'alice_bob')));
  await assertSucceeds(deleteDoc(doc(a, 'follows', 'alice_bob')));
});

test('connections: request → no duplicate → recipient accepts', async () => {
  const a = db('alice');
  const b = db('bob');
  await assertFails(request(a, 'alice', 'alice'));
  // can't create a request "from" someone else
  await assertFails(setDoc(doc(a, 'connections', pairId('bob', 'carol')), {
    users: ['bob', 'carol'], requesterId: 'bob', recipientId: 'carol', status: 'pending',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  }));
  // can't skip straight to accepted
  await assertFails(setDoc(doc(a, 'connections', pairId('alice', 'bob')), {
    users: ['alice', 'bob'], requesterId: 'alice', recipientId: 'bob', status: 'accepted',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(request(a, 'alice', 'bob'));
  // duplicates: neither side can create a second request for the pair
  await assertFails(request(a, 'alice', 'bob'));
  await assertFails(request(b, 'bob', 'alice'));
  // requester can't accept own request; outsider can't see it
  await assertFails(accept(a, 'alice', 'bob'));
  await assertFails(getDoc(doc(db('carol'), 'connections', pairId('alice', 'bob'))));
  // bob sees it in his incoming list and accepts
  const mine = await getDocs(query(collection(b, 'connections'), where('users', 'array-contains', 'bob')));
  assert.equal(mine.docs[0].data().status, 'pending');
  await assertSucceeds(accept(b, 'bob', 'alice'));
  // a non-existent pair reads as "not found", not "denied"
  await assertSucceeds(getDoc(doc(a, 'connections', pairId('alice', 'carol'))));
});

test('cancel and reject requests', async () => {
  await assertSucceeds(request(db('carol'), 'carol', 'bob'));
  await assertSucceeds(deleteDoc(doc(db('carol'), 'connections', pairId('carol', 'bob')))); // cancel
  await assertSucceeds(request(db('carol'), 'carol', 'bob'));
  await assertSucceeds(deleteDoc(doc(db('bob'), 'connections', pairId('carol', 'bob')))); // reject
  // an outsider can't delete someone else's request
  await assertSucceeds(request(db('carol'), 'carol', 'bob'));
  await assertFails(deleteDoc(doc(db('alice'), 'connections', pairId('carol', 'bob'))));
  await assertSucceeds(deleteDoc(doc(db('bob'), 'connections', pairId('carol', 'bob'))));
});

test('conversations: only accepted connections can start one', async () => {
  await assertFails(newConversation(db('carol'), 'carol', 'alice'));
  await assertSucceeds(newConversation(db('alice'), 'alice', 'bob'));
  await assertFails(getDoc(doc(db('carol'), 'conversations', pairId('alice', 'bob'))));
  const list = await getDocs(query(collection(db('bob'), 'conversations'),
    where('participants', 'array-contains', 'bob')));
  assert.equal(list.size, 1);
});

test('messaging: send, receive, unread, delivered, read, typing', async () => {
  const a = db('alice');
  const b = db('bob');
  const conv = pairId('alice', 'bob');
  const { commit, msgRef } = sendBatch(a, 'alice', 'bob', 'Hello Bob 👋');
  await assertSucceeds(commit());
  await assertSucceeds(sendBatch(a, 'alice', 'bob', 'Signed hello', { source: 'gesture' }).commit());

  const msgs = await getDocs(query(collection(b, 'conversations', conv, 'messages'),
    orderBy('createdAt', 'desc'), limit(50)));
  assert.equal(msgs.size, 2);
  assert.equal((await getDoc(doc(b, 'conversations', conv))).data().unread.bob, 2);
  // outsider can't read or write messages
  await assertFails(getDocs(collection(db('carol'), 'conversations', conv, 'messages')));
  await assertFails(sendBatch(db('carol'), 'carol', 'bob', 'spam').commit());
  // can't impersonate the sender
  await assertFails(setDoc(doc(collection(b, 'conversations', conv, 'messages')), {
    senderId: 'alice', text: 'fake', createdAt: serverTimestamp(), source: 'text',
    replyTo: null, deleted: false, deletedFor: [],
  }));
  // delivered + read receipts (own entries only)
  await assertSucceeds(updateDoc(doc(b, 'conversations', conv), { 'deliveredAt.bob': serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(b, 'conversations', conv), {
    'unread.bob': 0, 'readAt.bob': serverTimestamp(), 'deliveredAt.bob': serverTimestamp(),
  }));
  await assertFails(updateDoc(doc(b, 'conversations', conv), { 'readAt.alice': serverTimestamp() }));
  await assertFails(updateDoc(doc(a, 'conversations', conv), { 'unread.bob': 50 }));
  // typing indicator
  await assertSucceeds(updateDoc(doc(b, 'conversations', conv), { 'typing.bob': serverTimestamp() }));
  await assertSucceeds(updateDoc(doc(b, 'conversations', conv), { 'typing.bob': deleteField() }));
  await assertFails(updateDoc(doc(b, 'conversations', conv), { 'typing.alice': serverTimestamp() }));
  // reply to a specific message
  await assertSucceeds(sendBatch(b, 'bob', 'alice', 'Hi Alice!', {
    replyTo: { id: msgRef.id, text: 'Hello Bob 👋', senderId: 'alice' },
  }).commit());
  // lastMessage can't be forged to point at someone else's message
  await assertFails(updateDoc(doc(a, 'conversations', conv), {
    lastMessage: { text: 'x', senderId: 'alice', createdAt: serverTimestamp(), source: 'text',
      deleted: false, messageId: msgRef.id + 'nope' },
  }));
  // empty / oversized messages rejected
  await assertFails(sendBatch(a, 'alice', 'bob', '').commit());
  await assertFails(sendBatch(a, 'alice', 'bob', 'x'.repeat(4001)).commit());
});

test('delete for me / for everyone', async () => {
  const a = db('alice');
  const b = db('bob');
  const conv = pairId('alice', 'bob');
  const { commit, msgRef } = sendBatch(a, 'alice', 'bob', 'oops');
  await commit();
  await assertSucceeds(updateDoc(doc(b, 'conversations', conv, 'messages', msgRef.id),
    { deletedFor: arrayUnion('bob') }));
  // bob can't unsend alice's message, nor hide it for alice
  await assertFails(updateDoc(doc(b, 'conversations', conv, 'messages', msgRef.id),
    { deleted: true, text: '', replyTo: null }));
  await assertFails(updateDoc(doc(b, 'conversations', conv, 'messages', msgRef.id),
    { deletedFor: arrayUnion('alice') }));
  // alice unsends it and updates the preview
  await assertSucceeds(updateDoc(doc(a, 'conversations', conv, 'messages', msgRef.id),
    { deleted: true, text: '', replyTo: null }));
  await assertSucceeds(updateDoc(doc(a, 'conversations', conv),
    { 'lastMessage.text': '', 'lastMessage.deleted': true }));
  // messages can't be hard-deleted
  await assertFails(deleteDoc(doc(a, 'conversations', conv, 'messages', msgRef.id)));
  // clear chat (only my own marker)
  await assertSucceeds(updateDoc(doc(b, 'conversations', conv),
    { 'clearedAt.bob': serverTimestamp(), 'unread.bob': 0 }));
});

test('block: stops messages, follows and requests; unblock restores reads', async () => {
  const a = db('alice');
  const b = db('bob');
  await assertSucceeds(setDoc(doc(b, 'blocks', 'bob_alice'),
    { blockerId: 'bob', blockedId: 'alice', createdAt: serverTimestamp() }));
  await assertFails(setDoc(doc(a, 'blocks', 'bob_carol'),
    { blockerId: 'bob', blockedId: 'carol', createdAt: serverTimestamp() }));
  // alice can see she's blocked only via the specific doc, carol can't see it
  await assertSucceeds(getDoc(doc(a, 'blocks', 'bob_alice')));
  await assertFails(getDoc(doc(db('carol'), 'blocks', 'bob_alice')));
  // blocked: no messages either way, no follow, no request
  await assertFails(sendBatch(a, 'alice', 'bob', 'are you there?').commit());
  await assertFails(sendBatch(b, 'bob', 'alice', 'bye').commit());
  await assertFails(setDoc(doc(a, 'follows', 'alice_bob'),
    { followerId: 'alice', followeeId: 'bob', createdAt: serverTimestamp() }));
  // the blocker drops the connection (SocialRepository.block)
  await assertSucceeds(deleteDoc(doc(b, 'connections', pairId('alice', 'bob'))));
  await assertFails(request(a, 'alice', 'bob'));
  // history still readable by participants
  await assertSucceeds(getDocs(collection(a, 'conversations', pairId('alice', 'bob'), 'messages')));
  // only the blocker can unblock
  await assertFails(deleteDoc(doc(a, 'blocks', 'bob_alice')));
  await assertSucceeds(deleteDoc(doc(b, 'blocks', 'bob_alice')));
  // after unblock, still not connected → still can't message
  await assertFails(sendBatch(a, 'alice', 'bob', 'hi again').commit());
  // reconnect and it works again
  await assertSucceeds(request(a, 'alice', 'bob'));
  await assertSucceeds(accept(b, 'bob', 'alice'));
  await assertSucceeds(sendBatch(a, 'alice', 'bob', 'hi again').commit());
});

test('removing a connection stops messaging', async () => {
  await assertSucceeds(deleteDoc(doc(db('alice'), 'connections', pairId('alice', 'bob'))));
  await assertFails(sendBatch(db('bob'), 'bob', 'alice', 'still there?').commit());
});

test('username rename and account cleanup', async () => {
  const f = db('carol');
  await assertSucceeds(runTransaction(f, async (tx) => {
    tx.delete(doc(f, 'usernames', 'carol'));
    tx.set(doc(f, 'usernames', 'carol.new'), { uid: 'carol' });
    tx.update(doc(f, 'profiles', 'carol'), {
      uid: 'carol', name: 'Carol', nameLower: 'carol', username: 'carol.new',
      usernameLower: 'carol.new', bio: 'hi', photoUrl: '', online: true, lastSeen: serverTimestamp(),
    });
  }));
  // can't release a username still in use
  await assertFails(deleteDoc(doc(f, 'usernames', 'carol.new')));
  // footprint deletion (SocialRepository.deleteMyFootprint)
  const b = writeBatch(f);
  b.delete(doc(f, 'usernames', 'carol.new'));
  b.delete(doc(f, 'profiles', 'carol'));
  await assertSucceeds(b.commit());
});


test('regression: existing users/{uid}, history and learning rules unchanged', async () => {
  const a = db('alice');
  await assertSucceeds(setDoc(doc(a, 'users', 'alice'), { name: 'Alice', email: 'a@x.com' }));
  await assertSucceeds(getDoc(doc(a, 'users', 'alice')));
  await assertSucceeds(setDoc(doc(a, 'users', 'alice', 'history', 'h1'), { text: 'hello' }));
  await assertSucceeds(setDoc(doc(a, 'users', 'alice', 'learning', 'l1'), { score: 1 }));
  // FCM token storage used by messaging push (owner-only, merge)
  await assertSucceeds(setDoc(doc(a, 'users', 'alice'), { fcmTokens: arrayUnion('tok') }, { merge: true }));
  await assertFails(getDoc(doc(db('bob'), 'users', 'alice', 'history', 'h1')));
  await assertFails(setDoc(doc(db('bob'), 'users', 'alice', 'learning', 'l1'), { score: 9 }));
  // guests keep access to their own data
  await assertSucceeds(setDoc(doc(guestDb(), 'users', 'guest', 'history', 'h1'), { text: 'hi' }));
  // unknown collections stay locked
  await assertFails(getDoc(doc(a, 'random', 'x')));
});
