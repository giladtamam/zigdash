PRAGMA foreign_keys=OFF;
BEGIN TRANSACTION;
CREATE TABLE homes (id text primary key, token_hash text unique, created integer, kind text, expires_at integer, disabled_at integer);
INSERT INTO homes VALUES('8736dbd17f402c71','c50ae581e814571bf8c4f8c8c17db08dec0c6b1ecad983ba188ad7feec41375a',1793491200000,NULL,NULL,NULL);
INSERT INTO homes VALUES('e90cf092ff4c9363','ddb2a6240f878c217eee2b9450dd11e189acc1359c512179401ec0301632a775',1793491200000,'founder',1801267200000,NULL);
INSERT INTO homes VALUES('3349de708376d80b','a733fe8237f0b5e9f2bc57d91dc700a74eabd7af0e2a423146d61cdee6b6ec07',1793491200000,'founder',1793404800000,1793491200000);
CREATE TABLE phones (username text primary key, home text, pw_hash text, created integer);
INSERT INTO phones VALUES('phone-8736dbd17f402c71-29dc0a32391d2cd2','8736dbd17f402c71','6d0faaac62c35da46be6ee22ba23b644:e49b8d55bc6e8c7b46b4bf6b6e1565fba1a5d14d4b63d00059b9b53bbc8e5af1',1793491200000);
INSERT INTO phones VALUES('phone-e90cf092ff4c9363-56c406a11fefc4f3','e90cf092ff4c9363','d12d2ef103f79eda3bfbb1e25324f066:2807d5a4cfa35c3d5a7290cc22982bfafdc505b47e1fb92a7da5f659973665d1',1793491200000);
INSERT INTO phones VALUES('phone-3349de708376d80b-63aebbc9db4a6019','3349de708376d80b','fbbd6ebe9e08aca9d5c3de3ca7fb2851:28f266f387c95c7b6099a3d2b2d0e5c28ad83c86edecb1632a2214964920321f',1793491200000);
CREATE TABLE passes (hash text primary key, created integer, redeem_by integer, days integer,
      redeemed_at integer, redeem_nonce text, expires_at integer, revoked_at integer, home text);
INSERT INTO passes VALUES('e32cff2dffbbb301d08aa4d19addaf0f481b8397bbceaac551694c628bef76aa',1793491200000,1798675200000,90,1793491200000,'fixture-nonce-000001',1801267200000,NULL,'e90cf092ff4c9363');
INSERT INTO passes VALUES('1ce87992f007ecac1c6c865e2475ae7eb1960e44ea550cd5455909a45b6df40b',1793491200000,1798675200000,90,1793491200000,'fixture-nonce-000002',1801267200000,NULL,'3349de708376d80b');
CREATE TABLE chat_acls (home text, request_topic text, answer_topic text, primary key (home, request_topic));
CREATE TABLE tombstones (home text primary key, deleted_at integer, notified_at integer);
CREATE TABLE people (id text primary key, name text, phone_number text unique, email text, lang text,
      created integer, revoked_at integer);
CREATE TABLE people_phones (id text primary key, person text, public_key text unique, model text,
      approved integer, created integer, signed_in_at integer, revoked_at integer);
CREATE TABLE people_sessions (id text primary key, phone text, created integer, expires_at integer, revoked_at integer);
CREATE TABLE people_homes (person text, home text, role text, name text, primary key (person, home));
CREATE TABLE people_nonces (phone text, nonce text, seen_at integer, primary key (phone, nonce));
CREATE TABLE people_phone_homes (phone text, home text, approved integer, primary key (phone, home));
CREATE TABLE people_deleted (hash text primary key, deleted_at integer);
CREATE TABLE people_secrets (name text primary key, value blob);
INSERT INTO people_secrets VALUES('deleted numbers',X'0000000000000000000000000000000000000000000000000000000000000000');
CREATE TABLE people_preapproved (person text, home text, expires_at integer, primary key (person, home));
CREATE TABLE people_home_names (home text primary key, name text);
CREATE TABLE people_push (phone text primary key, endpoint text, p256dh text, auth text, created integer);
CREATE TABLE people_push_sent (phone text, at integer);
CREATE TABLE people_codes (contact text primary key, hash blob, salt text, device_pub text, model text,
      expires_at integer, tries integer, lang text, hub_home text);
CREATE TABLE people_signin_starts (key text, at integer);
CREATE TABLE people_svc (home text primary key, service_pub text, service_priv blob, engine_pub text, created integer);
CREATE TABLE installed_homes (home text primary key, since integer, state text, changed_at integer);
CREATE TABLE people_invites (id text primary key, home text, hash text unique, contact text, name text,
      created integer, expires_at integer, used_at integer, revoked_at integer, owner text);
CREATE TABLE people_presses (id text primary key, home text, gate text, person text, phone text,
      at integer, why text, method text, client_id text);
CREATE TABLE people_links (id text primary key, home text, gate text, gate_name text, label text,
      hash text unique, creator text, created integer, expires_at integer, presses integer, used integer default 0,
      revoked_at integer);
CREATE TABLE people_link_nonces (hash text primary key, link text, expires_at integer);
CREATE TABLE people_link_uses (id text primary key, link text, home text, creator text, at integer, why text);
CREATE TABLE people_audit (id integer primary key autoincrement, at integer, actor text, op text,
      args text, outcome text, subject text);
CREATE TABLE people_moves (id text primary key, home text, kind text, from_person text, to_contact text,
      phone text, remove_old integer, actor text, created integer, effective_at integer, token_hash text unique,
      sent_at integer, finished_at integer, outcome text);
CREATE UNIQUE INDEX people_email on people (email);
CREATE UNIQUE INDEX people_one_owner on people_homes (home) where role = 'owner';
CREATE INDEX people_nonces_seen on people_nonces (seen_at);
CREATE INDEX people_phones_person on people_phones (person);
CREATE INDEX people_sessions_phone on people_sessions (phone);
CREATE INDEX people_phone_homes_home on people_phone_homes (home);
CREATE INDEX people_push_sent_phone on people_push_sent (phone, at);
CREATE INDEX people_push_sent_at on people_push_sent (at);
CREATE INDEX people_signin_starts_key on people_signin_starts (key, at);
CREATE INDEX people_signin_starts_at on people_signin_starts (at);
CREATE INDEX people_invites_home on people_invites (home, created);
CREATE INDEX people_invites_contact on people_invites (contact);
CREATE INDEX people_invites_owner on people_invites (owner, created);
CREATE INDEX people_presses_person_at on people_presses (person, at);
CREATE INDEX people_presses_at on people_presses (at);
CREATE INDEX people_presses_client_at on people_presses (person, client_id, at);
CREATE INDEX people_links_home on people_links (home, created);
CREATE INDEX people_link_nonces_expires on people_link_nonces (expires_at);
CREATE INDEX people_link_uses_link on people_link_uses (link, at);
CREATE INDEX people_audit_at on people_audit (at);
CREATE INDEX people_moves_home on people_moves (home, finished_at);
CREATE UNIQUE INDEX people_moves_one_pending on people_moves (home) where finished_at is null;
COMMIT;
