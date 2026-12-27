import test from 'node:test';
import assert from 'node:assert/strict';
import { PageviewTracker } from '../build/modules/pageview.js';
import { ChatStore } from '../build/modules/store.js';
import { VisitorApi } from '../build/modules/api.js';
import { VisitorSocket } from '../build/modules/socket.js';
import { WIDGET_LANGS, widgetStrings } from '../build/modules/i18n.js';
import { resolveOptions } from '../build/modules/config.js';

const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Installs a minimal window/location/document/history shim for SPA navigation tests. */
function withFakeBrowser(initialUrl, initialTitle, initialReferrer, fn) {
  const listeners = new Map();
  const state = { url: initialUrl, title: initialTitle, referrer: initialReferrer };
  const origPush = function origPushState(_data, _unused, url) {
    if (url) state.url = String(url);
  };
  const origReplace = function origReplaceState(_data, _unused, url) {
    if (url) state.url = String(url);
  };
  const fakeHistory = {
    pushState: origPush,
    replaceState: origReplace,
  };
  const fakeWindow = {
    history: fakeHistory,
    addEventListener(type, cb) {
      if (!listeners.has(type)) listeners.set(type, new Set());
      listeners.get(type).add(cb);
    },
    removeEventListener(type, cb) {
      listeners.get(type)?.delete(cb);
    },
    dispatch(type) {
      for (const cb of listeners.get(type) ?? []) cb();
    },
  };
  const prevWindow = globalThis.window;
  const prevLocation = globalThis.location;
  const prevDocument = globalThis.document;
  globalThis.window = fakeWindow;
  globalThis.location = {
    get href() {
      return state.url;
    },
  };
  globalThis.document = {
    get title() {
      return state.title;
    },
    get referrer() {
      return state.referrer;
    },
    visibilityState: 'visible',
    addEventListener() {},
    removeEventListener() {},
    hasFocus: () => true,
  };
  return Promise.resolve()
    .then(() => fn({ state, fakeWindow, fakeHistory, origPush, origReplace }))
    .finally(() => {
      globalThis.window = prevWindow;
      globalThis.location = prevLocation;
      globalThis.document = prevDocument;
    });
}

test('PageviewTracker reports init, deduplicates consecutive URLs, tracks SPA navigation, and restores history on stop', async () => {
  await withFakeBrowser('https://example.com/home', 'Home', 'https://google.com', async ({ state, fakeWindow, fakeHistory, origPush, origReplace }) => {
    const events = [];
    const tracker = new PageviewTracker({
      debounceMs: 25,
      onPageview: (pv) => events.push(pv),
    });

    tracker.start();
    assert.equal(events.length, 1);
    assert.deepEqual(events[0], {
      url: 'https://example.com/home',
      title: 'Home',
      referrer: 'https://google.com',
    });

    // Identical consecutive URL must be deduplicated.
    fakeHistory.replaceState({}, '', 'https://example.com/home');
    await delay(45);
    assert.equal(events.length, 1);

    // SPA pushState navigation reports new URL and title.
    state.title = 'Pricing';
    fakeHistory.pushState({}, '', 'https://example.com/pricing');
    await delay(45);
    assert.equal(events.length, 2);
    assert.equal(events[1].url, 'https://example.com/pricing');
    assert.equal(events[1].title, 'Pricing');

    // Hashchange navigation reports new hash URL.
    state.url = 'https://example.com/pricing#faq';
    state.title = 'FAQ';
    fakeWindow.dispatch('hashchange');
    await delay(45);
    assert.equal(events.length, 3);
    assert.equal(events[2].url, 'https://example.com/pricing#faq');

    // Popstate navigation reports back/forward transition.
    state.url = 'https://example.com/docs';
    state.title = 'Docs';
    fakeWindow.dispatch('popstate');
    await delay(45);
    assert.equal(events.length, 4);
    assert.equal(events[3].url, 'https://example.com/docs');

    // Stopping restores original history methods cleanly and stops reporting.
    tracker.stop();
    assert.equal(fakeHistory.pushState, origPush);
    assert.equal(fakeHistory.replaceState, origReplace);

    state.url = 'https://example.com/after-stop';
    fakeHistory.pushState({}, '', 'https://example.com/after-stop');
    fakeWindow.dispatch('popstate');
    await delay(45);
    assert.equal(events.length, 4);
  });
});

test('ChatStore reports pageviews on init and throttles typing draft at 600ms with 200-char cap and clear/send stop', async () => {
  await withFakeBrowser('https://shop.example.com/cart', 'Cart', 'https://shop.example.com/', async () => {
    const pageviews = [];
    const typingCalls = [];
    const origConnect = VisitorSocket.prototype.connect;
    const origClose = VisitorSocket.prototype.close;
    const origBootstrap = VisitorApi.prototype.bootstrap;
    const origList = VisitorApi.prototype.listConversations;
    const origPage = VisitorApi.prototype.pageMessages;
    const origMarkRead = VisitorApi.prototype.markRead;
    const origMarkDelivered = VisitorApi.prototype.markDelivered;
    const origPageview = VisitorApi.prototype.reportPageview;
    const origTyping = VisitorApi.prototype.typing;
    const origSend = VisitorApi.prototype.sendMessage;
    const origGetConv = VisitorApi.prototype.getConversation;

    VisitorSocket.prototype.connect = function () {};
    VisitorSocket.prototype.close = function () {};
    VisitorApi.prototype.bootstrap = async () => ({
      token: 'tok-1',
      visitorId: 'vis-1',
      expiresIn: 3600,
      inbox: { id: 'inbox-1', name: 'Support' },
      agentsOnline: 1,
      aiEnabled: true,
      acceptingLiveChat: true,
    });
    VisitorApi.prototype.listConversations = async () => ({
      items: [{ id: 'conv-1', status: 'OPEN', lastSequence: 0 }],
    });
    VisitorApi.prototype.pageMessages = async () => ({ items: [], hasOlder: false, lastSequence: 0 });
    VisitorApi.prototype.markRead = async () => ({});
    VisitorApi.prototype.markDelivered = async () => ({});
    VisitorApi.prototype.reportPageview = async (input) => {
      pageviews.push(input);
      return {};
    };
    VisitorApi.prototype.typing = async (id, input) => {
      typingCalls.push({ id, ...input });
      throw new Error('simulated network failure');
    };
    VisitorApi.prototype.sendMessage = async (id, input) => ({
      id: 'msg-1',
      conversationId: id,
      senderType: 'VISITOR',
      sequence: 1,
      messageType: 'TEXT',
      content: input.content,
      clientMessageId: input.clientMessageId,
      createdAt: new Date().toISOString(),
    });
    VisitorApi.prototype.getConversation = async (id) => ({ id, status: 'OPEN', lastSequence: 1 });

    const store = new ChatStore(resolveOptions({ endpoint: 'http://localhost', inboxKey: 'pk-1', storage: '' }));
    try {
      await store.init();
      assert.equal(pageviews.length, 1);
      assert.deepEqual(pageviews[0], {
        visitorId: 'vis-1',
        inboxId: 'inbox-1',
        url: 'https://shop.example.com/cart',
        title: 'Cart',
        referrer: 'https://shop.example.com/',
      });

      // First keystroke fires immediately with truncated 200-char draft and fails silently.
      const longDraft = 'A'.repeat(260);
      store.notifyTyping(longDraft);
      assert.equal(typingCalls.length, 1);
      assert.equal(typingCalls[0].id, 'conv-1');
      assert.equal(typingCalls[0].typing, true);
      assert.equal(typingCalls[0].draft.length, 200);

      // Rapid updates within 600ms coalesce into one trailing call.
      store.notifyTyping('second draft');
      store.notifyTyping('latest draft');
      assert.equal(typingCalls.length, 1);
      await delay(650);
      assert.equal(typingCalls.length, 2);
      assert.deepEqual(typingCalls[1], { id: 'conv-1', typing: true, draft: 'latest draft' });

      // Clearing input immediately sends typing: false with empty draft.
      store.notifyTyping('');
      assert.equal(typingCalls.length, 3);
      assert.deepEqual(typingCalls[2], { id: 'conv-1', typing: false, draft: '' });

      // Sending a message after typing sends typing: false.
      store.notifyTyping('about to send');
      assert.equal(typingCalls.length, 4);
      await store.send('about to send');
      assert.equal(typingCalls.length, 5);
      assert.deepEqual(typingCalls[4], { id: 'conv-1', typing: false, draft: '' });
    } finally {
      store.destroy();
      VisitorSocket.prototype.connect = origConnect;
      VisitorSocket.prototype.close = origClose;
      VisitorApi.prototype.bootstrap = origBootstrap;
      VisitorApi.prototype.listConversations = origList;
      VisitorApi.prototype.pageMessages = origPage;
      VisitorApi.prototype.markRead = origMarkRead;
      VisitorApi.prototype.markDelivered = origMarkDelivered;
      VisitorApi.prototype.reportPageview = origPageview;
      VisitorApi.prototype.typing = origTyping;
      VisitorApi.prototype.sendMessage = origSend;
      VisitorApi.prototype.getConversation = origGetConv;
    }
  });
});

test('Offline ticket workflow auto-opens when acceptingLiveChat is false, submits tickets, and supports all 6 languages', async () => {
  // Verify all 6 supported widget languages define non-empty offline ticket strings.
  for (const { code } of WIDGET_LANGS) {
    const s = widgetStrings(code);
    assert.ok(s.offlineBarText.length > 0, `${code}.offlineBarText`);
    assert.ok(s.offlineLeaveMessage.length > 0, `${code}.offlineLeaveMessage`);
    assert.ok(s.ticketTitle.length > 0, `${code}.ticketTitle`);
    assert.ok(s.ticketSubmit.length > 0, `${code}.ticketSubmit`);
    assert.ok(s.ticketSuccessTitle.length > 0, `${code}.ticketSuccessTitle`);
    assert.ok(s.ticketNoLabel.length > 0, `${code}.ticketNoLabel`);
  }

  const submittedPayloads = [];
  const origConnect = VisitorSocket.prototype.connect;
  const origClose = VisitorSocket.prototype.close;
  const origBootstrap = VisitorApi.prototype.bootstrap;
  const origList = VisitorApi.prototype.listConversations;
  const origPageview = VisitorApi.prototype.reportPageview;
  const origCreateTicket = VisitorApi.prototype.createTicket;

  VisitorSocket.prototype.connect = function () {};
  VisitorSocket.prototype.close = function () {};
  VisitorApi.prototype.bootstrap = async () => ({
    token: 'tok-off',
    visitorId: 'vis-off',
    expiresIn: 3600,
    inbox: { id: 'inbox-off', name: 'Support' },
    agentsOnline: 0,
    aiEnabled: false,
    acceptingLiveChat: false,
  });
  VisitorApi.prototype.listConversations = async () => ({ items: [] });
  VisitorApi.prototype.reportPageview = async () => ({});
  VisitorApi.prototype.createTicket = async (input) => {
    submittedPayloads.push(input);
    return { id: 'tk-1', ticketNo: 'TK-20261227-001', subject: input.subject, status: 'OPEN' };
  };

  const store = new ChatStore(resolveOptions({ endpoint: 'http://localhost', inboxKey: 'pk-off', storage: '' }));
  try {
    await store.init();
    assert.equal(store.snapshot.acceptingLiveChat, false);
    assert.equal(store.snapshot.offlineTicket.open, true);

    // Validation blocks incomplete form submission.
    const invalid = await store.submitOfflineTicket({ contactName: '', contact: '', subject: '', description: '' });
    assert.equal(invalid, undefined);
    assert.ok(store.snapshot.offlineTicket.error);
    assert.equal(submittedPayloads.length, 0);

    // Email contact routes to contactEmail and returns ticketNo confirmation.
    const created = await store.submitOfflineTicket({
      contactName: 'Alice',
      contact: 'alice@example.com',
      subject: 'Billing inquiry',
      description: 'Need an invoice copy for order #42',
    });
    assert.equal(created?.ticketNo, 'TK-20261227-001');
    assert.equal(submittedPayloads.length, 1);
    assert.equal(submittedPayloads[0].contactEmail, 'alice@example.com');
    assert.equal(submittedPayloads[0].contactPhone, undefined);
    assert.equal(store.snapshot.offlineTicket.submitting, false);
    assert.equal(store.snapshot.offlineTicket.submitted?.ticketNo, 'TK-20261227-001');

    // Resetting clears confirmation while keeping the form open; phone routes to contactPhone.
    store.resetOfflineTicket();
    assert.equal(store.snapshot.offlineTicket.open, true);
    assert.equal(store.snapshot.offlineTicket.submitted, undefined);
    await store.submitOfflineTicket({
      contactName: 'Bob',
      contact: '+1-555-0100',
      subject: '',
      description: 'Callback requested for onboarding',
    });
    assert.equal(submittedPayloads.length, 2);
    assert.equal(submittedPayloads[1].contactEmail, undefined);
    assert.equal(submittedPayloads[1].contactPhone, '+1-555-0100');
    assert.equal(submittedPayloads[1].subject, 'Callback requested for onboarding');

    // Closing hides the ticket card.
    store.closeOfflineTicket();
    assert.equal(store.snapshot.offlineTicket.open, false);
  } finally {
    store.destroy();
    VisitorSocket.prototype.connect = origConnect;
    VisitorSocket.prototype.close = origClose;
    VisitorApi.prototype.bootstrap = origBootstrap;
    VisitorApi.prototype.listConversations = origList;
    VisitorApi.prototype.reportPageview = origPageview;
    VisitorApi.prototype.createTicket = origCreateTicket;
  }
});
