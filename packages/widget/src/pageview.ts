/** Snapshot of browser page metadata captured for a pageview event. */
export interface PageviewSnapshot {
  /** Full page URL from `location.href`. */
  url: string;
  /** Document title at the moment of capture. */
  title: string;
  /** Document referrer URL if available. */
  referrer: string;
}

/** Configuration options for {@link PageviewTracker}. */
export interface PageviewTrackerOptions {
  /** Callback invoked with deduplicated pageview metadata. */
  onPageview: (snapshot: PageviewSnapshot) => void;
  /** Debounce interval in milliseconds for rapid SPA route updates (default 250ms). */
  debounceMs?: number;
  /** Optional custom reader for current page metadata, primarily for testing. */
  readLocation?: () => PageviewSnapshot | undefined;
}

/**
 * Tracks initial page load and Single-Page Application (SPA) navigation events
 * (`popstate`, `hashchange`, `history.pushState`, and `history.replaceState`)
 * with debounce, consecutive-URL deduplication, and cleanup-safe restoration.
 */
export class PageviewTracker {
  readonly #onPageview: (snapshot: PageviewSnapshot) => void;
  readonly #debounceMs: number;
  readonly #readLocation: () => PageviewSnapshot | undefined;
  #active = false;
  #lastUrl = '';
  #timer?: ReturnType<typeof setTimeout>;
  #origPushState?: History['pushState'];
  #origReplaceState?: History['replaceState'];
  #wrappedPushState?: History['pushState'];
  #wrappedReplaceState?: History['replaceState'];
  readonly #onRouteEvent = (): void => {
    this.#scheduleReport();
  };

  /** Creates a new tracker bound to the provided reporting callback. */
  constructor(options: PageviewTrackerOptions) {
    this.#onPageview = options.onPageview;
    this.#debounceMs = options.debounceMs ?? 250;
    this.#readLocation = options.readLocation ?? PageviewTracker.#defaultReadLocation;
  }

  /**
   * Begins listening for SPA navigation events and immediately reports the
   * current pageview when available. Safe to call multiple times.
   */
  start(): void {
    if (this.#active) {
      return;
    }
    this.#active = true;
    if (typeof window !== 'undefined') {
      window.addEventListener('popstate', this.#onRouteEvent);
      window.addEventListener('hashchange', this.#onRouteEvent);
      this.#wrapHistory();
    }
    this.#emitCurrent();
  }

  /**
   * Stops listening for navigation events, clears pending timers, and restores
   * wrapped `history.pushState` / `history.replaceState` methods if untouched.
   */
  stop(): void {
    if (!this.#active) {
      return;
    }
    this.#active = false;
    if (this.#timer) {
      clearTimeout(this.#timer);
      this.#timer = undefined;
    }
    if (typeof window !== 'undefined') {
      window.removeEventListener('popstate', this.#onRouteEvent);
      window.removeEventListener('hashchange', this.#onRouteEvent);
      this.#restoreHistory();
    }
  }

  /** Resets deduplication state so the next route check reports even if the URL matches. */
  reset(): void {
    this.#lastUrl = '';
  }

  /** Wraps `history.pushState` and `history.replaceState` to detect SPA route changes. */
  #wrapHistory(): void {
    if (typeof window === 'undefined' || !window.history) {
      return;
    }
    const historyRef = window.history;
    const origPush = historyRef.pushState;
    const origReplace = historyRef.replaceState;
    if (typeof origPush === 'function') {
      this.#origPushState = origPush;
      const tracker = this;
      const wrappedPush: History['pushState'] = function pushStateWrapper(
        this: History,
        ...args: Parameters<History['pushState']>
      ): void {
        origPush.apply(this, args);
        if (tracker.#active) {
          tracker.#scheduleReport();
        }
      };
      this.#wrappedPushState = wrappedPush;
      try {
        historyRef.pushState = wrappedPush;
      } catch {
        this.#origPushState = undefined;
        this.#wrappedPushState = undefined;
      }
    }
    if (typeof origReplace === 'function') {
      this.#origReplaceState = origReplace;
      const tracker = this;
      const wrappedReplace: History['replaceState'] = function replaceStateWrapper(
        this: History,
        ...args: Parameters<History['replaceState']>
      ): void {
        origReplace.apply(this, args);
        if (tracker.#active) {
          tracker.#scheduleReport();
        }
      };
      this.#wrappedReplaceState = wrappedReplace;
      try {
        historyRef.replaceState = wrappedReplace;
      } catch {
        this.#origReplaceState = undefined;
        this.#wrappedReplaceState = undefined;
      }
    }
  }

  /** Restores the original History methods when they still reference this tracker's wrappers. */
  #restoreHistory(): void {
    if (typeof window === 'undefined' || !window.history) {
      return;
    }
    const historyRef = window.history;
    if (this.#origPushState && historyRef.pushState === this.#wrappedPushState) {
      try {
        historyRef.pushState = this.#origPushState;
      } catch {
        // Ignore non-writable history implementations.
      }
    }
    if (this.#origReplaceState && historyRef.replaceState === this.#wrappedReplaceState) {
      try {
        historyRef.replaceState = this.#origReplaceState;
      } catch {
        // Ignore non-writable history implementations.
      }
    }
    this.#origPushState = undefined;
    this.#origReplaceState = undefined;
    this.#wrappedPushState = undefined;
    this.#wrappedReplaceState = undefined;
  }

  /** Schedules a debounced pageview report to coalesce rapid navigation mutations. */
  #scheduleReport(): void {
    if (!this.#active) {
      return;
    }
    if (this.#timer) {
      clearTimeout(this.#timer);
    }
    if (this.#debounceMs <= 0) {
      this.#emitCurrent();
      return;
    }
    this.#timer = setTimeout(() => {
      this.#timer = undefined;
      if (this.#active) {
        this.#emitCurrent();
      }
    }, this.#debounceMs);
  }

  /** Reads current location metadata and emits it if the URL changed since the last report. */
  #emitCurrent(): void {
    const current = this.#readLocation();
    if (!current || !current.url || current.url === this.#lastUrl) {
      return;
    }
    this.#lastUrl = current.url;
    this.#onPageview(current);
  }

  /** Reads URL, document title, and referrer from the active browser environment. */
  static #defaultReadLocation(): PageviewSnapshot | undefined {
    if (typeof location === 'undefined' || !location.href) {
      return undefined;
    }
    return {
      url: location.href,
      title: typeof document !== 'undefined' ? document.title || '' : '',
      referrer: typeof document !== 'undefined' ? document.referrer || '' : '',
    };
  }
}
