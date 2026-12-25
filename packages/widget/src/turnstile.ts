import { getActiveWidgetLang, widgetStrings } from './i18n.js';

const TURNSTILE_SCRIPT_URL = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

interface TurnstileApi {
  render: (container: HTMLElement | string, options: Record<string, unknown>) => string;
  remove: (widgetId: string) => void;
}

declare global {
  interface Window {
    turnstile?: TurnstileApi;
  }
}

let scriptPromise: Promise<void> | undefined;

/**
 * 在宿主文档中按需注入 Cloudflare Turnstile 显式渲染脚本，并确保全局只加载一次。
 * 非浏览器环境（如单测）下直接安全返回。
 */
function ensureTurnstileScript(): Promise<void> {
  if (typeof document === 'undefined' || typeof window === 'undefined') {
    return Promise.resolve();
  }
  if (window.turnstile && typeof window.turnstile.render === 'function') {
    return Promise.resolve();
  }
  if (scriptPromise) {
    return scriptPromise;
  }
  scriptPromise = new Promise<void>((resolve, reject) => {
    const existing = document.querySelector<HTMLScriptElement>('script[data-keenchat-turnstile-js]');
    if (existing) {
      existing.addEventListener('load', () => resolve(), { once: true });
      existing.addEventListener('error', () => reject(new Error(widgetStrings(getActiveWidgetLang()).turnstileLoadFailed)), { once: true });
      return;
    }
    const script = document.createElement('script');
    script.src = TURNSTILE_SCRIPT_URL;
    script.async = true;
    script.defer = true;
    script.setAttribute('data-keenchat-turnstile-js', '1');
    script.onload = () => resolve();
    script.onerror = () => {
      scriptPromise = undefined;
      reject(new Error(widgetStrings(getActiveWidgetLang()).turnstileLoadFailed));
    };
    (document.head ?? document.documentElement).appendChild(script);
  });
  return scriptPromise;
}

/**
 * 在客服面板打开时提前预加载 Turnstile 脚本，消除首次发送消息时的网络等待延迟。
 */
export function preloadTurnstile(siteKey?: string): void {
  if (!siteKey || typeof document === 'undefined') {
    return;
  }
  void ensureTurnstileScript().catch(() => undefined);
}

/**
 * 在 Light DOM 浮层容器内执行无感 Turnstile 验证并返回一次性令牌。
 * 正常访客全程无感知自动通过；仅疑似异常流量触发交互卡片时才展示居中浮层。
 */
export async function acquireTurnstileToken(siteKey: string, action = 'chat_start'): Promise<string> {
  if (!siteKey || typeof document === 'undefined' || typeof window === 'undefined') {
    return '';
  }
  await ensureTurnstileScript();
  const api = window.turnstile;
  if (!api || typeof api.render !== 'function') {
    throw new Error(widgetStrings(getActiveWidgetLang()).turnstileNotReady);
  }

  const hostBox = document.createElement('div');
  hostBox.setAttribute('data-keenchat-turnstile', '1');
  hostBox.style.cssText =
    'position:fixed;right:24px;bottom:96px;z-index:2147483647;background:transparent;pointer-events:auto;';
  (document.body ?? document.documentElement).appendChild(hostBox);

  let widgetId = '';
  const cleanup = (): void => {
    if (widgetId) {
      try {
        api.remove(widgetId);
      } catch {
        // 忽略组件已卸载时的清理异常
      }
      widgetId = '';
    }
    hostBox.remove();
  };

  return new Promise<string>((resolve, reject) => {
    let settled = false;
    const timer = setTimeout(() => {
      if (settled) return;
      settled = true;
      cleanup();
      reject(new Error(widgetStrings(getActiveWidgetLang()).turnstileTimeout));
    }, 15_000);

    const finish = (token?: string, errMessage?: string): void => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      cleanup();
      if (errMessage) {
        reject(new Error(errMessage));
      } else {
        resolve(token ?? '');
      }
    };

    try {
      widgetId = api.render(hostBox, {
        sitekey: siteKey,
        action,
        appearance: 'interaction-only',
        'before-interactive-callback': () => {
          hostBox.style.cssText =
            'position:fixed;right:24px;bottom:96px;z-index:2147483647;padding:10px 12px;border-radius:14px;background:#ffffff;border:1px solid #e2e7ff;box-shadow:0 16px 40px rgba(19,27,46,0.16);pointer-events:auto;';
        },
        'after-interactive-callback': () => {
          hostBox.style.cssText =
            'position:fixed;right:24px;bottom:96px;z-index:2147483647;background:transparent;pointer-events:auto;';
        },
        callback: (token: string) => finish(token),
        'error-callback': () => finish(undefined, widgetStrings(getActiveWidgetLang()).turnstileIncomplete),
        'expired-callback': () => finish(undefined, widgetStrings(getActiveWidgetLang()).turnstileExpired),
      });
    } catch {
      finish(undefined, widgetStrings(getActiveWidgetLang()).turnstileInitFailed);
    }
  });
}
