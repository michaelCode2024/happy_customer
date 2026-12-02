=== KeenChat – Live Chat & Telegram Support ===
Contributors: keenchat
Tags: live chat, telegram, customer support, woocommerce chat, ai chatbot
Requires at least: 6.2
Tested up to: 7.1.5
Requires PHP: 7.4
Stable tag: 1.1.1
License: GPLv2 or later
License URI: https://www.gnu.org/licenses/gpl-2.0.html

Bilingual (EN / 中文) live chat widget for WordPress & WooCommerce. Answer visitors right from Telegram, or connect KeenChat AI Cloud.

== Description ==

**KeenChat** lets solo founders, WooCommerce merchants, and agencies answer website visitors in real time right from their phone using **Telegram** — with built-in **English / 中文** one-click switching and zero monthly per-seat SaaS fees.

### Two Flexible Modes

1. **Direct Telegram Bridge (100% Free, Zero External Server)**
   * Visitors chat in a clean floating widget on your WordPress or WooCommerce site (with a built-in `EN / 中文` switcher).
   * Messages arrive instantly in your Telegram (including the WooCommerce product title, price, and page URL).
   * Simply **swipe/reply** to the message inside Telegram — your answer appears straight inside the visitor's browser chat box!

2. **Self-Hosted KeenChat AI Server Mode (Optional Upgrade)**
   * Connect to a self-hosted KeenChat Docker server to unlock WebSocket instant streaming, `pgvector` AI Knowledge Base auto-replies, multi-agent desktop/mobile consoles, voice notes, and file attachments.

== External services ==

This plugin connects to external APIs **only** when explicitly configured by the site administrator:

1. **Telegram Bot API (`https://api.telegram.org`)**:
   * Used in Direct Telegram Mode when the administrator configures a Telegram Bot Token and Chat ID to deliver visitor chat messages and register the reply webhook.
   * Service provided by Telegram Messenger Inc.: [Terms of Service](https://telegram.org/tos) | [Privacy Policy](https://telegram.org/privacy).

2. **KeenChat AI Cloud / Self-Hosted Server Mode (`https://chat.kitspry.com` or custom server)**:
   * Used only when the administrator selects "Connect KeenChat AI Cloud / Self-Hosted Server". Transmits visitor chat messages and display name/page context to the configured KeenChat endpoint.
   * Service documentation & policies: [Terms of Service](https://kitspry.com/terms/) | [Privacy Policy](https://kitspry.com/privacy-policy/).

== Installation ==

1. Upload the `keenchat-live-chat` folder to `/wp-content/plugins/`, or install the plugin ZIP via the WordPress Plugins screen.
2. Activate the plugin through the **Plugins** menu in WordPress.
3. Go to **Settings → KeenChat**, paste your `@BotFather` **Bot Token** and **Chat ID**, save settings, and click **Connect Telegram 2-Way Webhook**.

== Changelog ==

= 1.1.1 =
* Updated WordPress compatibility metadata, expanded External Services policy links, and made the optional credit link opt-in (disabled by default) per WordPress.org guidelines.

= 1.1.0 =
* Updated default accent color to KitSpry Luminous (#635BFF), pre-filled KeenChat Cloud endpoint, and added 1-click cloud workspace onboarding links.

= 1.0.0 =
* Initial public release with bilingual (`EN / 中文`) widget, Direct 2-Way Telegram Bridge, WooCommerce context detection, and Self-Hosted KeenChat Server integration.
