<?php
/**
 * Plugin Name:       KeenChat – Live Chat & Telegram Support
 * Plugin URI:        https://kitspry.com/keenchat/
 * Description:       Bilingual (English / 中文) lightweight live chat widget for WordPress & WooCommerce. Answer website visitors directly from Telegram, or connect your KeenChat AI Cloud / self-hosted server.
 * Version:           1.1.1
 * Requires at least: 6.2
 * Requires PHP:      7.4
 * Author:            KeenChat Contributors
 * License:           GPLv2 or later
 * License URI:       https://www.gnu.org/licenses/gpl-2.0.html
 * Text Domain:       keenchat-live-chat-telegram-support
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

define( 'KEENCHAT_WP_VERSION', '1.1.1' );
define( 'KEENCHAT_WP_DIR', plugin_dir_path( __FILE__ ) );
define( 'KEENCHAT_WP_URL', plugin_dir_url( __FILE__ ) );

function keenchat_wp_activate() {
	global $wpdb;
	$table_name      = $wpdb->prefix . 'keenchat_messages';
	$charset_collate = $wpdb->get_charset_collate();

	$sql = "CREATE TABLE {$table_name} (
		id bigint(20) unsigned NOT NULL AUTO_INCREMENT,
		session_id varchar(64) NOT NULL,
		sender_type varchar(16) NOT NULL DEFAULT 'VISITOR',
		sender_name varchar(120) NOT NULL DEFAULT '',
		content text NOT NULL,
		page_url varchar(500) NOT NULL DEFAULT '',
		tg_message_id bigint(20) NOT NULL DEFAULT 0,
		created_at datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
		PRIMARY KEY  (id),
		KEY idx_session_id (session_id, id),
		KEY idx_tg_msg (tg_message_id)
	) {$charset_collate};";

	require_once ABSPATH . 'wp-admin/includes/upgrade.php';
	dbDelta( $sql );

	$opts = get_option( 'keenchat_wp_settings', array() );
	if ( empty( $opts['webhook_secret'] ) ) {
		$opts['webhook_secret'] = wp_generate_password( 32, false, false );
	}
	if ( empty( $opts['hmac_secret'] ) ) {
		$opts['hmac_secret'] = wp_generate_password( 32, false, false );
	}
	update_option( 'keenchat_wp_settings', $opts );
}
register_activation_hook( __FILE__, 'keenchat_wp_activate' );

function keenchat_wp_get_settings() {
	$defaults = array(
		'enabled'         => '1',
		'mode'            => 'telegram_direct',
		'default_lang'    => 'en',
		'bot_token'       => '',
		'chat_id'         => '',
		'webhook_secret'  => '',
		'hmac_secret'     => '',
		'pro_endpoint'    => 'https://chat.kitspry.com',
		'pro_inbox_key'   => '',
		'pro_store_url'   => 'https://kitspry.com/keenchat/',
		'widget_title'    => 'Live Support',
		'widget_subtitle' => 'We reply directly from Telegram',
		'welcome_message' => 'Hi there! How can we help you today?',
		'placeholder'     => 'Type a message…',
		'primary_color'   => '#635BFF',
		'position'        => 'right',
		'show_powered_by' => '0',
	);
	$saved    = get_option( 'keenchat_wp_settings', array() );
	return wp_parse_args( is_array( $saved ) ? $saved : array(), $defaults );
}

function keenchat_wp_sign_session( $session_id ) {
	$settings = keenchat_wp_get_settings();
	$secret   = ! empty( $settings['hmac_secret'] ) ? $settings['hmac_secret'] : wp_salt( 'auth' );
	return hash_hmac( 'sha256', $session_id, $secret );
}

function keenchat_wp_verify_session( $session_id, $signature ) {
	if ( empty( $session_id ) || empty( $signature ) || ! preg_match( '/^[a-zA-Z0-9_-]{12,64}$/', $session_id ) ) {
		return false;
	}
	return hash_equals( keenchat_wp_sign_session( $session_id ), (string) $signature );
}

function keenchat_wp_enqueue_frontend() {
	if ( is_admin() ) {
		return;
	}
	$settings = keenchat_wp_get_settings();
	if ( '1' !== $settings['enabled'] ) {
		return;
	}

	$page_context = '';
	if ( function_exists( 'is_product' ) && is_product() ) {
		$product = wc_get_product( get_the_ID() );
		if ( $product ) {
			$page_context = sprintf( '%s (%s)', $product->get_name(), wp_strip_all_tags( wc_price( $product->get_price() ) ) );
		}
	}

	$visitor_name = '';
	if ( is_user_logged_in() ) {
		$user         = wp_get_current_user();
		$visitor_name = $user->display_name ? $user->display_name : $user->user_login;
	}

	if ( 'self_hosted' === $settings['mode'] ) {
		$endpoint  = untrailingslashit( esc_url_raw( $settings['pro_endpoint'] ) );
		$inbox_key = sanitize_text_field( $settings['pro_inbox_key'] );
		if ( empty( $endpoint ) || empty( $inbox_key ) ) {
			return;
		}
		wp_enqueue_script( 'keenchat-pro-widget', $endpoint . '/widget.js', array(), KEENCHAT_WP_VERSION, true );
		$inline = 'window.KeenChatSettings = ' . wp_json_encode(
			array(
				'endpoint'     => $endpoint,
				'inboxKey'     => $inbox_key,
				'locale'       => $settings['default_lang'],
				'title'        => $settings['widget_title'],
				'primaryColor' => $settings['primary_color'],
				'position'     => $settings['position'],
				'displayName'  => $visitor_name,
				'subject'      => $page_context,
			)
		) . ';';
		wp_add_inline_script( 'keenchat-pro-widget', $inline, 'before' );
		return;
	}

	if ( empty( $settings['bot_token'] ) || empty( $settings['chat_id'] ) ) {
		return;
	}

	wp_enqueue_style( 'keenchat-wp-widget', KEENCHAT_WP_URL . 'assets/css/keenchat-wp-widget.css', array(), KEENCHAT_WP_VERSION );
	wp_enqueue_script( 'keenchat-wp-widget', KEENCHAT_WP_URL . 'assets/js/keenchat-wp-widget.js', array(), KEENCHAT_WP_VERSION, true );
	wp_localize_script(
		'keenchat-wp-widget',
		'KeenChatWP',
		array(
			'restUrl'        => esc_url_raw( rest_url( 'keenchat/v1' ) ),
			'defaultLang'    => $settings['default_lang'],
			'title'          => $settings['widget_title'],
			'subtitle'       => $settings['widget_subtitle'],
			'welcomeMessage' => $settings['welcome_message'],
			'placeholder'    => $settings['placeholder'],
			'primaryColor'   => $settings['primary_color'],
			'position'       => $settings['position'],
			'visitorName'    => $visitor_name,
			'pageContext'    => $page_context,
			'showPoweredBy'  => '1' === $settings['show_powered_by'],
			'poweredByUrl'   => esc_url_raw( $settings['pro_store_url'] ),
		)
	);
}
add_action( 'wp_enqueue_scripts', 'keenchat_wp_enqueue_frontend' );

function keenchat_wp_register_rest() {
	register_rest_route(
		'keenchat/v1',
		'/session',
		array(
			'methods'             => WP_REST_Server::CREATABLE,
			'callback'            => 'keenchat_wp_rest_session',
			'permission_callback' => '__return_true',
		)
	);
	register_rest_route(
		'keenchat/v1',
		'/messages',
		array(
			array(
				'methods'             => WP_REST_Server::READABLE,
				'callback'            => 'keenchat_wp_rest_list_messages',
				'permission_callback' => '__return_true',
			),
			array(
				'methods'             => WP_REST_Server::CREATABLE,
				'callback'            => 'keenchat_wp_rest_post_message',
				'permission_callback' => '__return_true',
			),
		)
	);
	register_rest_route(
		'keenchat/v1',
		'/telegram-webhook',
		array(
			'methods'             => WP_REST_Server::CREATABLE,
			'callback'            => 'keenchat_wp_rest_telegram_webhook',
			'permission_callback' => '__return_true',
		)
	);
}
add_action( 'rest_api_init', 'keenchat_wp_register_rest' );

function keenchat_wp_rest_session() {
	$session_id = 'kc_' . strtolower( wp_generate_password( 20, false, false ) );
	return new WP_REST_Response(
		array(
			'sessionId' => $session_id,
			'token'     => keenchat_wp_sign_session( $session_id ),
		),
		200
	);
}

function keenchat_wp_rest_list_messages( WP_REST_Request $request ) {
	global $wpdb;
	$session_id = sanitize_text_field( (string) $request->get_param( 'sessionId' ) );
	$token      = sanitize_text_field( (string) $request->get_param( 'token' ) );
	$after_id   = absint( $request->get_param( 'after' ) );

	if ( ! keenchat_wp_verify_session( $session_id, $token ) ) {
		return new WP_Error( 'keenchat_forbidden', __( 'Invalid chat session.', 'keenchat-live-chat-telegram-support' ), array( 'status' => 403 ) );
	}

	$table = $wpdb->prefix . 'keenchat_messages';
	// phpcs:ignore WordPress.DB.DirectDatabaseQuery.DirectQuery, WordPress.DB.DirectDatabaseQuery.NoCaching
	$rows = $wpdb->get_results(
		$wpdb->prepare(
			'SELECT id, sender_type AS senderType, sender_name AS senderName, content, created_at AS createdAt FROM %i WHERE session_id = %s AND id > %d ORDER BY id ASC LIMIT 50',
			$table,
			$session_id,
			$after_id
		),
		ARRAY_A
	);
	return new WP_REST_Response( array( 'items' => is_array( $rows ) ? $rows : array() ), 200 );
}

function keenchat_wp_rest_post_message( WP_REST_Request $request ) {
	global $wpdb;
	$settings = keenchat_wp_get_settings();
	if ( empty( $settings['bot_token'] ) || empty( $settings['chat_id'] ) ) {
		return new WP_Error( 'keenchat_unconfigured', __( 'Chat is currently unavailable.', 'keenchat-live-chat-telegram-support' ), array( 'status' => 503 ) );
	}

	$session_id   = sanitize_text_field( (string) $request->get_param( 'sessionId' ) );
	$token        = sanitize_text_field( (string) $request->get_param( 'token' ) );
	$content      = sanitize_textarea_field( (string) $request->get_param( 'content' ) );
	$visitor_name = sanitize_text_field( (string) $request->get_param( 'visitorName' ) );
	$page_url     = esc_url_raw( (string) $request->get_param( 'pageUrl' ) );
	$page_context = sanitize_text_field( (string) $request->get_param( 'pageContext' ) );

	if ( ! keenchat_wp_verify_session( $session_id, $token ) ) {
		return new WP_Error( 'keenchat_forbidden', __( 'Invalid chat session.', 'keenchat-live-chat-telegram-support' ), array( 'status' => 403 ) );
	}

	$content = trim( $content );
	if ( '' === $content || mb_strlen( $content ) > 2000 ) {
		return new WP_Error( 'keenchat_empty', __( 'Please enter a valid message.', 'keenchat-live-chat-telegram-support' ), array( 'status' => 400 ) );
	}

	$rate_key = 'kc_rl_' . md5( $session_id );
	$count    = (int) get_transient( $rate_key );
	if ( $count >= 15 ) {
		return new WP_Error( 'keenchat_rate_limited', __( 'Too many messages. Please wait a moment.', 'keenchat-live-chat-telegram-support' ), array( 'status' => 429 ) );
	}
	set_transient( $rate_key, $count + 1, MINUTE_IN_SECONDS );

	if ( '' === $visitor_name ) {
		$visitor_name = 'Visitor #' . substr( $session_id, -6 );
	}

	$tg_lines   = array();
	$tg_lines[] = sprintf( '💬 [%s] %s', wp_specialchars_decode( get_bloginfo( 'name' ), ENT_QUOTES ), $visitor_name );
	if ( '' !== $page_context ) {
		$tg_lines[] = '🛍 ' . $page_context;
	}
	if ( '' !== $page_url ) {
		$tg_lines[] = '🔗 ' . $page_url;
	}
	$tg_lines[] = '────────────────';
	$tg_lines[] = $content;
	$tg_lines[] = '';
	$tg_lines[] = '↩️ Reply to this message to answer live';
	$tg_lines[] = '#KCWP:' . $session_id;

	$api_url  = 'https://api.telegram.org/bot' . rawurlencode( $settings['bot_token'] ) . '/sendMessage';
	$response = wp_remote_post(
		$api_url,
		array(
			'timeout' => 12,
			'headers' => array( 'Content-Type' => 'application/json' ),
			'body'    => wp_json_encode(
				array(
					'chat_id'                  => $settings['chat_id'],
					'text'                     => implode( "\n", $tg_lines ),
					'disable_web_page_preview' => true,
				)
			),
		)
	);

	$tg_msg_id = 0;
	if ( ! is_wp_error( $response ) && 200 === wp_remote_retrieve_response_code( $response ) ) {
		$decoded = json_decode( wp_remote_retrieve_body( $response ), true );
		if ( ! empty( $decoded['result']['message_id'] ) ) {
			$tg_msg_id = (int) $decoded['result']['message_id'];
		}
	}

	$table = $wpdb->prefix . 'keenchat_messages';
	// phpcs:ignore WordPress.DB.DirectDatabaseQuery.DirectQuery
	$wpdb->insert(
		$table,
		array(
			'session_id'    => $session_id,
			'sender_type'   => 'VISITOR',
			'sender_name'   => $visitor_name,
			'content'       => $content,
			'page_url'      => $page_url,
			'tg_message_id' => $tg_msg_id,
			'created_at'    => current_time( 'mysql', true ),
		),
		array( '%s', '%s', '%s', '%s', '%s', '%d', '%s' )
	);

	return new WP_REST_Response(
		array(
			'id'         => (int) $wpdb->insert_id,
			'senderType' => 'VISITOR',
			'senderName' => $visitor_name,
			'content'    => $content,
			'createdAt'  => gmdate( 'c' ),
		),
		201
	);
}

function keenchat_wp_rest_telegram_webhook( WP_REST_Request $request ) {
	global $wpdb;
	$settings = keenchat_wp_get_settings();
	$expected = (string) $settings['webhook_secret'];
	$provided = (string) $request->get_header( 'x-telegram-bot-api-secret-token' );

	if ( '' === $expected || ! hash_equals( $expected, $provided ) ) {
		return new WP_Error( 'keenchat_unauthorized', 'Unauthorized', array( 'status' => 401 ) );
	}

	$payload = $request->get_json_params();
	if ( empty( $payload['message'] ) || ! is_array( $payload['message'] ) ) {
		return new WP_REST_Response( array( 'ok' => true ), 200 );
	}

	$msg = $payload['message'];
	if ( ! empty( $msg['from']['is_bot'] ) || empty( $msg['text'] ) || empty( $msg['reply_to_message'] ) ) {
		return new WP_REST_Response( array( 'ok' => true ), 200 );
	}

	$chat_id = isset( $msg['chat']['id'] ) ? (string) $msg['chat']['id'] : '';
	if ( $chat_id !== trim( (string) $settings['chat_id'] ) ) {
		return new WP_REST_Response( array( 'ok' => true ), 200 );
	}

	$reply_text = isset( $msg['reply_to_message']['text'] ) ? (string) $msg['reply_to_message']['text'] : '';
	$session_id = '';
	if ( preg_match( '/#KCWP:([a-zA-Z0-9_-]{12,64})/', $reply_text, $matches ) ) {
		$session_id = sanitize_text_field( $matches[1] );
	}

	if ( '' === $session_id ) {
		return new WP_REST_Response( array( 'ok' => true ), 200 );
	}

	$agent_name = 'Support';
	if ( ! empty( $msg['from']['first_name'] ) ) {
		$agent_name = sanitize_text_field( trim( $msg['from']['first_name'] . ' ' . ( $msg['from']['last_name'] ?? '' ) ) );
	}

	$table = $wpdb->prefix . 'keenchat_messages';
	// phpcs:ignore WordPress.DB.DirectDatabaseQuery.DirectQuery
	$wpdb->insert(
		$table,
		array(
			'session_id'  => $session_id,
			'sender_type' => 'AGENT',
			'sender_name' => $agent_name,
			'content'     => sanitize_textarea_field( (string) $msg['text'] ),
			'created_at'  => current_time( 'mysql', true ),
		),
		array( '%s', '%s', '%s', '%s', '%s' )
	);

	return new WP_REST_Response( array( 'ok' => true ), 200 );
}

function keenchat_wp_admin_menu() {
	add_options_page(
		__( 'KeenChat Live Chat', 'keenchat-live-chat-telegram-support' ),
		__( 'KeenChat', 'keenchat-live-chat-telegram-support' ),
		'manage_options',
		'keenchat-live-chat',
		'keenchat_wp_render_settings_page'
	);
}
add_action( 'admin_menu', 'keenchat_wp_admin_menu' );

function keenchat_wp_handle_admin_actions() {
	if ( ! current_user_can( 'manage_options' ) ) {
		return;
	}

	if ( isset( $_POST['keenchat_save_settings'] ) ) {
		check_admin_referer( 'keenchat_save_settings_nonce' );
		$current = keenchat_wp_get_settings();
		$updated = array(
			'enabled'         => isset( $_POST['enabled'] ) ? '1' : '0',
			'mode'            => ( isset( $_POST['mode'] ) && 'self_hosted' === $_POST['mode'] ) ? 'self_hosted' : 'telegram_direct',
			'default_lang'    => ( isset( $_POST['default_lang'] ) && 'zh' === $_POST['default_lang'] ) ? 'zh' : 'en',
			'bot_token'       => isset( $_POST['bot_token'] ) ? sanitize_text_field( wp_unslash( $_POST['bot_token'] ) ) : '',
			'chat_id'         => isset( $_POST['chat_id'] ) ? sanitize_text_field( wp_unslash( $_POST['chat_id'] ) ) : '',
			'webhook_secret'  => $current['webhook_secret'],
			'hmac_secret'     => $current['hmac_secret'],
			'pro_endpoint'    => isset( $_POST['pro_endpoint'] ) ? esc_url_raw( wp_unslash( $_POST['pro_endpoint'] ) ) : '',
			'pro_inbox_key'   => isset( $_POST['pro_inbox_key'] ) ? sanitize_text_field( wp_unslash( $_POST['pro_inbox_key'] ) ) : '',
			'pro_store_url'   => isset( $_POST['pro_store_url'] ) ? esc_url_raw( wp_unslash( $_POST['pro_store_url'] ) ) : $current['pro_store_url'],
			'widget_title'    => isset( $_POST['widget_title'] ) ? sanitize_text_field( wp_unslash( $_POST['widget_title'] ) ) : 'Live Support',
			'widget_subtitle' => isset( $_POST['widget_subtitle'] ) ? sanitize_text_field( wp_unslash( $_POST['widget_subtitle'] ) ) : '',
			'welcome_message' => isset( $_POST['welcome_message'] ) ? sanitize_textarea_field( wp_unslash( $_POST['welcome_message'] ) ) : '',
			'placeholder'     => isset( $_POST['placeholder'] ) ? sanitize_text_field( wp_unslash( $_POST['placeholder'] ) ) : 'Type a message…',
			'primary_color'   => isset( $_POST['primary_color'] ) ? sanitize_hex_color( wp_unslash( $_POST['primary_color'] ) ) : '#635BFF',
			'position'        => ( isset( $_POST['position'] ) && 'left' === $_POST['position'] ) ? 'left' : 'right',
			'show_powered_by' => isset( $_POST['show_powered_by'] ) ? '1' : '0',
		);
		update_option( 'keenchat_wp_settings', $updated );
		add_settings_error( 'keenchat_messages', 'keenchat_saved', __( 'Settings saved.', 'keenchat-live-chat-telegram-support' ), 'updated' );
	}

	if ( isset( $_POST['keenchat_register_webhook'] ) ) {
		check_admin_referer( 'keenchat_register_webhook_nonce' );
		$settings = keenchat_wp_get_settings();
		if ( empty( $settings['bot_token'] ) ) {
			add_settings_error( 'keenchat_messages', 'keenchat_no_token', __( 'Please save your Telegram Bot Token first.', 'keenchat-live-chat-telegram-support' ), 'error' );
			return;
		}
		$webhook_url = rest_url( 'keenchat/v1/telegram-webhook' );
		$api_url     = 'https://api.telegram.org/bot' . rawurlencode( $settings['bot_token'] ) . '/setWebhook';
		$res         = wp_remote_post(
			$api_url,
			array(
				'timeout' => 12,
				'body'    => array(
					'url'             => $webhook_url,
					'secret_token'    => $settings['webhook_secret'],
					'allowed_updates' => wp_json_encode( array( 'message' ) ),
				),
			)
		);
		if ( is_wp_error( $res ) ) {
			add_settings_error( 'keenchat_messages', 'keenchat_wh_err', $res->get_error_message(), 'error' );
		} else {
			$body = json_decode( wp_remote_retrieve_body( $res ), true );
			if ( ! empty( $body['ok'] ) ) {
				add_settings_error( 'keenchat_messages', 'keenchat_wh_ok', __( 'Telegram 2-way webhook connected successfully!', 'keenchat-live-chat-telegram-support' ), 'updated' );
			} else {
				$desc = isset( $body['description'] ) ? sanitize_text_field( $body['description'] ) : 'Unknown Telegram API error.';
				add_settings_error( 'keenchat_messages', 'keenchat_wh_fail', $desc, 'error' );
			}
		}
	}
}
add_action( 'admin_init', 'keenchat_wp_handle_admin_actions' );

/**
 * 渲染 WordPress 后台 KeenChat 插件配置页，提供 Telegram 直连与 KeenChat 云端/自托管两种接入模式。
 */
function keenchat_wp_render_settings_page() {
	if ( ! current_user_can( 'manage_options' ) ) {
		return;
	}
	$settings = keenchat_wp_get_settings();
	?>
	<div class="wrap">
		<h1><?php esc_html_e( 'KeenChat – Live Chat & Telegram Support', 'keenchat-live-chat-telegram-support' ); ?></h1>
		<div class="notice notice-info" style="padding:14px 16px;margin:14px 0;border-left-color:#635BFF;">
			<p style="margin:0 0 8px;"><strong><?php esc_html_e( 'KeenChat AI Cloud (7-Day Free Trial + Self-Service USDT Upgrade)', 'keenchat-live-chat-telegram-support' ); ?></strong></p>
			<p style="margin:0 0 10px;"><?php esc_html_e( 'Want WebSocket streaming, AI Knowledge Base auto-replies, and team agent seats? Create a free workspace in seconds to get your Inbox Key.', 'keenchat-live-chat-telegram-support' ); ?></p>
			<a class="button button-primary" style="background:#635BFF;border-color:#635BFF;" href="https://chat.kitspry.com/console/?surface=agent" target="_blank" rel="noopener"><?php esc_html_e( 'Create Free Cloud Workspace & Get Inbox Key ↗', 'keenchat-live-chat-telegram-support' ); ?></a>
			<a class="button" style="margin-left:8px;" href="https://kitspry.com/keenchat/" target="_blank" rel="noopener"><?php esc_html_e( 'View Plans & Docs ↗', 'keenchat-live-chat-telegram-support' ); ?></a>
		</div>
		<?php settings_errors( 'keenchat_messages' ); ?>
		<form method="post" action="">
			<?php wp_nonce_field( 'keenchat_save_settings_nonce' ); ?>
			<table class="form-table" role="presentation">
				<tr>
					<th scope="row"><?php esc_html_e( 'Enable Live Chat Widget', 'keenchat-live-chat-telegram-support' ); ?></th>
					<td><label><input type="checkbox" name="enabled" value="1" <?php checked( '1', $settings['enabled'] ); ?>> <?php esc_html_e( 'Show floating chat button on frontend pages', 'keenchat-live-chat-telegram-support' ); ?></label></td>
				</tr>
				<tr>
					<th scope="row"><?php esc_html_e( 'Default Widget Language', 'keenchat-live-chat-telegram-support' ); ?></th>
					<td>
						<select name="default_lang">
							<option value="en" <?php selected( 'en', $settings['default_lang'] ); ?>>English (visitors can switch EN / 中文)</option>
							<option value="zh" <?php selected( 'zh', $settings['default_lang'] ); ?>>简体中文 (访客可一键切换 中 / EN)</option>
						</select>
					</td>
				</tr>
				<tr>
					<th scope="row"><?php esc_html_e( 'Connection Mode', 'keenchat-live-chat-telegram-support' ); ?></th>
					<td>
						<label style="display:block;margin-bottom:8px;"><input type="radio" name="mode" value="telegram_direct" <?php checked( 'telegram_direct', $settings['mode'] ); ?>> <strong><?php esc_html_e( 'Direct Telegram Bridge (Free — Zero external server)', 'keenchat-live-chat-telegram-support' ); ?></strong></label>
						<label style="display:block;"><input type="radio" name="mode" value="self_hosted" <?php checked( 'self_hosted', $settings['mode'] ); ?>> <strong><?php esc_html_e( 'Connect KeenChat AI Cloud / Self-Hosted Server', 'keenchat-live-chat-telegram-support' ); ?></strong></label>
					</td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_bot_token"><?php esc_html_e( 'Telegram Bot Token', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><input type="password" id="kc_bot_token" name="bot_token" value="<?php echo esc_attr( $settings['bot_token'] ); ?>" class="regular-text" autocomplete="off"></td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_chat_id"><?php esc_html_e( 'Telegram Chat / Group ID', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><input type="text" id="kc_chat_id" name="chat_id" value="<?php echo esc_attr( $settings['chat_id'] ); ?>" class="regular-text" placeholder="-1001234567890 or 123456789"></td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_pro_endpoint"><?php esc_html_e( 'KeenChat Server URL', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><input type="url" id="kc_pro_endpoint" name="pro_endpoint" value="<?php echo esc_attr( $settings['pro_endpoint'] ); ?>" class="regular-text" placeholder="https://chat.kitspry.com"></td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_pro_inbox"><?php esc_html_e( 'Self-Hosted Inbox Key', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><input type="text" id="kc_pro_inbox" name="pro_inbox_key" value="<?php echo esc_attr( $settings['pro_inbox_key'] ); ?>" class="regular-text" placeholder="demo-web"></td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_title"><?php esc_html_e( 'Widget Title', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><input type="text" id="kc_title" name="widget_title" value="<?php echo esc_attr( $settings['widget_title'] ); ?>" class="regular-text"></td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_welcome"><?php esc_html_e( 'Welcome Message', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><textarea id="kc_welcome" name="welcome_message" rows="2" class="large-text"><?php echo esc_textarea( $settings['welcome_message'] ); ?></textarea></td>
				</tr>
				<tr>
					<th scope="row"><label for="kc_color"><?php esc_html_e( 'Brand Accent Color', 'keenchat-live-chat-telegram-support' ); ?></label></th>
					<td><input type="color" id="kc_color" name="primary_color" value="<?php echo esc_attr( $settings['primary_color'] ); ?>"></td>
				</tr>
				<tr>
					<th scope="row"><?php esc_html_e( 'Footer Attribution', 'keenchat-live-chat-telegram-support' ); ?></th>
					<td><label><input type="checkbox" name="show_powered_by" value="1" <?php checked( '1', $settings['show_powered_by'] ); ?>> <?php esc_html_e( 'Display subtle "Powered by KeenChat" link', 'keenchat-live-chat-telegram-support' ); ?></label></td>
				</tr>
			</table>
			<?php submit_button( __( 'Save Settings', 'keenchat-live-chat-telegram-support' ), 'primary', 'keenchat_save_settings' ); ?>
		</form>
		<hr>
		<form method="post" action="">
			<?php wp_nonce_field( 'keenchat_register_webhook_nonce' ); ?>
			<?php submit_button( __( 'Connect Telegram 2-Way Webhook', 'keenchat-live-chat-telegram-support' ), 'secondary', 'keenchat_register_webhook', false ); ?>
		</form>
	</div>
	<?php
}
