CREATE TABLE IF NOT EXISTS buscare_demo_config (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  che_do_demo BOOLEAN NOT NULL DEFAULT FALSE,
  cap_nhat_boi_id INT REFERENCES nguoi_dung(id) ON DELETE SET NULL,
  cap_nhat_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO buscare_demo_config (id, che_do_demo)
VALUES (1, FALSE)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS buscare_demo_config_audit (
  id BIGSERIAL PRIMARY KEY,
  che_do_demo_cu BOOLEAN NOT NULL,
  che_do_demo_moi BOOLEAN NOT NULL,
  nguoi_thuc_hien_id INT NOT NULL REFERENCES nguoi_dung(id),
  tao_luc TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_buscare_demo_config_audit_tao_luc
  ON buscare_demo_config_audit (tao_luc DESC, id DESC);

ALTER TABLE buscare_demo_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE buscare_demo_config_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE buscare_demo_config FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON TABLE buscare_demo_config_audit FROM anon, authenticated;
REVOKE ALL PRIVILEGES ON SEQUENCE buscare_demo_config_audit_id_seq
  FROM anon, authenticated;
