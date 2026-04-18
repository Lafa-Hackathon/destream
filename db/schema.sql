-- DeStream baseline MySQL schema (MVP-first, scale-ready)

CREATE TABLE users (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  email VARCHAR(255) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NULL,
  display_name VARCHAR(120) NOT NULL,
  status ENUM('active','disabled','pending') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE workspaces (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  name VARCHAR(180) NOT NULL,
  slug VARCHAR(180) NOT NULL UNIQUE,
  owner_user_id BIGINT NOT NULL,
  plan_tier ENUM('free','pro','business','enterprise') NOT NULL DEFAULT 'free',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (owner_user_id) REFERENCES users(id)
);

CREATE TABLE workspace_members (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  user_id BIGINT NOT NULL,
  role ENUM('owner','admin','editor','moderator','analyst','viewer') NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_workspace_user (workspace_id, user_id),
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (user_id) REFERENCES users(id)
);

CREATE TABLE connected_channels (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  platform ENUM('youtube','facebook','twitch','linkedin','tiktok','instagram','custom_rtmp') NOT NULL,
  external_channel_id VARCHAR(255) NOT NULL,
  channel_name VARCHAR(255) NOT NULL,
  status ENUM('active','disconnected','error') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_workspace_platform_external (workspace_id, platform, external_channel_id),
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id)
);

CREATE TABLE channel_tokens (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  channel_id BIGINT NOT NULL,
  token_encrypted TEXT NOT NULL,
  refresh_token_encrypted TEXT NULL,
  expires_at DATETIME NULL,
  scopes TEXT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (channel_id) REFERENCES connected_channels(id)
);

CREATE TABLE streams (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  title VARCHAR(255) NOT NULL,
  description TEXT NULL,
  status ENUM('draft','scheduled','live','ended','failed') NOT NULL DEFAULT 'draft',
  scheduled_start_at DATETIME NULL,
  created_by BIGINT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (created_by) REFERENCES users(id)
);

CREATE TABLE stream_sessions (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  stream_id BIGINT NOT NULL,
  ingest_url VARCHAR(512) NOT NULL,
  stream_key_encrypted TEXT NOT NULL,
  started_at DATETIME NULL,
  ended_at DATETIME NULL,
  session_status ENUM('created','starting','live','ending','ended','error') NOT NULL DEFAULT 'created',
  reconnect_count INT NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (stream_id) REFERENCES streams(id)
);

CREATE TABLE stream_destinations (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  stream_session_id BIGINT NOT NULL,
  channel_id BIGINT NOT NULL,
  destination_status ENUM('pending','starting','live','degraded','failed','stopped') NOT NULL DEFAULT 'pending',
  platform_stream_id VARCHAR(255) NULL,
  last_error TEXT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_session_channel (stream_session_id, channel_id),
  FOREIGN KEY (stream_session_id) REFERENCES stream_sessions(id),
  FOREIGN KEY (channel_id) REFERENCES connected_channels(id)
);

CREATE TABLE stream_metrics (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  stream_session_id BIGINT NOT NULL,
  channel_id BIGINT NULL,
  metric_ts DATETIME NOT NULL,
  concurrent_viewers INT NULL,
  total_views INT NULL,
  chat_messages INT NULL,
  likes INT NULL,
  bitrate_kbps INT NULL,
  fps DECIMAL(5,2) NULL,
  dropped_frames INT NULL,
  FOREIGN KEY (stream_session_id) REFERENCES stream_sessions(id),
  FOREIGN KEY (channel_id) REFERENCES connected_channels(id),
  KEY idx_metrics_session_ts (stream_session_id, metric_ts)
);

CREATE TABLE chat_messages (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  stream_session_id BIGINT NOT NULL,
  channel_id BIGINT NOT NULL,
  platform_message_id VARCHAR(255) NOT NULL,
  author_name VARCHAR(255) NOT NULL,
  body TEXT NOT NULL,
  is_flagged TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL,
  ingested_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_platform_msg (channel_id, platform_message_id),
  KEY idx_chat_session_created (stream_session_id, created_at),
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (stream_session_id) REFERENCES stream_sessions(id),
  FOREIGN KEY (channel_id) REFERENCES connected_channels(id)
);

CREATE TABLE moderation_actions (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  stream_session_id BIGINT NOT NULL,
  chat_message_id BIGINT NULL,
  action ENUM('mute','hide','block','flag','unflag') NOT NULL,
  reason VARCHAR(255) NULL,
  performed_by BIGINT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (stream_session_id) REFERENCES stream_sessions(id),
  FOREIGN KEY (chat_message_id) REFERENCES chat_messages(id),
  FOREIGN KEY (performed_by) REFERENCES users(id)
);

CREATE TABLE ai_prompts (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  user_id BIGINT NOT NULL,
  prompt_text TEXT NOT NULL,
  intent VARCHAR(120) NULL,
  status ENUM('received','planned','executed','blocked','failed') NOT NULL DEFAULT 'received',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (user_id) REFERENCES users(id),
  KEY idx_ai_prompt_workspace_created (workspace_id, created_at)
);

CREATE TABLE ai_actions (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  ai_prompt_id BIGINT NOT NULL,
  action_type VARCHAR(120) NOT NULL,
  action_payload JSON NOT NULL,
  status ENUM('pending','success','failed','blocked') NOT NULL DEFAULT 'pending',
  error_message TEXT NULL,
  executed_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (ai_prompt_id) REFERENCES ai_prompts(id)
);

CREATE TABLE schedules (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  stream_id BIGINT NOT NULL,
  rule_rrule VARCHAR(512) NULL,
  timezone VARCHAR(64) NOT NULL,
  next_run_at DATETIME NULL,
  is_enabled TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (stream_id) REFERENCES streams(id)
);

CREATE TABLE branding_profiles (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  name VARCHAR(180) NOT NULL,
  theme_type ENUM('corporate','church','gaming','ecommerce','education','conference','custom') NOT NULL DEFAULT 'custom',
  config_json JSON NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id)
);

CREATE TABLE media_assets (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  asset_type ENUM('logo','overlay','intro','outro','recording','clip','thumbnail','report') NOT NULL,
  storage_key VARCHAR(512) NOT NULL,
  content_type VARCHAR(120) NOT NULL,
  size_bytes BIGINT NOT NULL,
  created_by BIGINT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (created_by) REFERENCES users(id),
  KEY idx_media_workspace_type (workspace_id, asset_type)
);

CREATE TABLE recordings (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  stream_session_id BIGINT NOT NULL,
  media_asset_id BIGINT NOT NULL,
  duration_seconds INT NOT NULL,
  status ENUM('processing','ready','failed') NOT NULL DEFAULT 'processing',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (stream_session_id) REFERENCES stream_sessions(id),
  FOREIGN KEY (media_asset_id) REFERENCES media_assets(id)
);

CREATE TABLE clips (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  recording_id BIGINT NOT NULL,
  media_asset_id BIGINT NOT NULL,
  title VARCHAR(255) NOT NULL,
  start_second INT NOT NULL,
  end_second INT NOT NULL,
  source ENUM('manual','ai') NOT NULL DEFAULT 'manual',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (recording_id) REFERENCES recordings(id),
  FOREIGN KEY (media_asset_id) REFERENCES media_assets(id)
);

CREATE TABLE reports (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  stream_session_id BIGINT NULL,
  report_type ENUM('summary','analytics_pdf','analytics_csv','moderation') NOT NULL,
  media_asset_id BIGINT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (stream_session_id) REFERENCES stream_sessions(id),
  FOREIGN KEY (media_asset_id) REFERENCES media_assets(id)
);

CREATE TABLE notifications (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  user_id BIGINT NULL,
  channel ENUM('email','inapp','webhook','slack') NOT NULL,
  event_type VARCHAR(120) NOT NULL,
  payload_json JSON NOT NULL,
  status ENUM('queued','sent','failed') NOT NULL DEFAULT 'queued',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (user_id) REFERENCES users(id)
);

CREATE TABLE subscriptions (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  provider ENUM('stripe') NOT NULL DEFAULT 'stripe',
  provider_customer_id VARCHAR(255) NOT NULL,
  provider_subscription_id VARCHAR(255) NOT NULL,
  plan_tier ENUM('free','pro','business','enterprise') NOT NULL,
  status ENUM('active','trialing','past_due','canceled') NOT NULL,
  current_period_end DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_provider_subscription (provider, provider_subscription_id),
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id)
);

CREATE TABLE billing_transactions (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NOT NULL,
  subscription_id BIGINT NULL,
  provider_invoice_id VARCHAR(255) NOT NULL,
  amount_cents INT NOT NULL,
  currency CHAR(3) NOT NULL DEFAULT 'USD',
  status ENUM('paid','open','void','failed') NOT NULL,
  billed_at DATETIME NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (workspace_id) REFERENCES workspaces(id),
  FOREIGN KEY (subscription_id) REFERENCES subscriptions(id)
);

CREATE TABLE audit_logs (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  workspace_id BIGINT NULL,
  user_id BIGINT NULL,
  request_id VARCHAR(120) NULL,
  actor_type ENUM('user','system','ai_agent') NOT NULL,
  action VARCHAR(160) NOT NULL,
  resource_type VARCHAR(120) NOT NULL,
  resource_id VARCHAR(120) NULL,
  metadata_json JSON NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_audit_workspace_created (workspace_id, created_at),
  KEY idx_audit_request_id (request_id)
);

CREATE TABLE api_logs (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  service_name VARCHAR(120) NOT NULL,
  request_id VARCHAR(120) NOT NULL,
  path VARCHAR(255) NOT NULL,
  method VARCHAR(16) NOT NULL,
  status_code INT NOT NULL,
  latency_ms INT NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_api_service_created (service_name, created_at),
  KEY idx_api_request_id (request_id)
);

CREATE TABLE system_alerts (
  id BIGINT PRIMARY KEY AUTO_INCREMENT,
  severity ENUM('info','warning','critical') NOT NULL,
  source_service VARCHAR(120) NOT NULL,
  alert_type VARCHAR(160) NOT NULL,
  message TEXT NOT NULL,
  is_resolved TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  resolved_at DATETIME NULL,
  KEY idx_alerts_severity_created (severity, created_at)
);
