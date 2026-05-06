BEGIN;

-- =========================================================
-- 004_seed.sql
-- Static seed data
-- Requires: 001_types.sql, 002_tables.sql, 003_triggers.sql
-- =========================================================

INSERT INTO roles (code, name) VALUES
  ('OWNER_MANAGER', 'Owner/Manager'),
  ('TECHNICIAN', 'Technician/Worker'),
  ('RECEPTION', 'Reception')
ON CONFLICT (code) DO NOTHING;

INSERT INTO users (username, full_name, is_active)
VALUES ('system', 'System Bootstrap User', TRUE)
ON CONFLICT (username) DO NOTHING;

INSERT INTO job_states (code, is_terminal) VALUES
  ('Created', FALSE),
  ('Estimated', FALSE),
  ('Approved', FALSE),
  ('In Progress', FALSE),
  ('Pending Internal QC', FALSE),
  ('Pending Customer Acceptance', FALSE),
  ('Rework', FALSE),
  ('Completed', FALSE),
  ('Closed', TRUE),
  ('On Hold', FALSE),
  ('Cancelled', TRUE)
ON CONFLICT (code) DO NOTHING;

INSERT INTO job_state_transition_rules (from_state_code, to_state_code, requires_reason) VALUES
  ('Created', 'Estimated', FALSE),
  ('Estimated', 'Approved', FALSE),
  ('Estimated', 'On Hold', TRUE),
  ('Estimated', 'Cancelled', TRUE),
  ('Approved', 'In Progress', FALSE),
  ('Approved', 'On Hold', TRUE),
  ('In Progress', 'Pending Internal QC', FALSE),
  ('In Progress', 'On Hold', TRUE),
  ('In Progress', 'Cancelled', TRUE),
  ('Pending Internal QC', 'Pending Customer Acceptance', FALSE),
  ('Pending Internal QC', 'Rework', TRUE),
  ('Pending Customer Acceptance', 'Completed', FALSE),
  ('Pending Customer Acceptance', 'Rework', TRUE),
  ('Rework', 'Pending Internal QC', FALSE),
  ('Rework', 'On Hold', TRUE),
  ('Rework', 'Cancelled', TRUE),
  ('Completed', 'Closed', FALSE),
  ('On Hold', 'Approved', TRUE),
  ('On Hold', 'In Progress', TRUE),
  ('On Hold', 'Cancelled', TRUE)
ON CONFLICT (from_state_code, to_state_code) DO NOTHING;

INSERT INTO system_settings (setting_key, setting_value, updated_by) VALUES
  ('significant_change_absolute_threshold_vnd', '1000000', (SELECT id FROM users WHERE username = 'system')),
  ('significant_change_percentage_threshold', '10', (SELECT id FROM users WHERE username = 'system')),
  ('rework_alert_threshold', '2', (SELECT id FROM users WHERE username = 'system')),
  ('rework_mandatory_review_threshold', '3', (SELECT id FROM users WHERE username = 'system')),
  ('rework_cost_escalation_percent', '20', (SELECT id FROM users WHERE username = 'system')),
  ('high_load_capacity', '10', (SELECT id FROM users WHERE username = 'system')),
  ('default_debt_due_days', '30', (SELECT id FROM users WHERE username = 'system'))
ON CONFLICT (setting_key) DO UPDATE
SET setting_value = EXCLUDED.setting_value,
    updated_by = EXCLUDED.updated_by,
    updated_at = CURRENT_TIMESTAMP;

COMMIT;
