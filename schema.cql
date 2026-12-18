-- Keyspace Shoutter
CREATE KEYSPACE IF NOT EXISTS shoutter
  WITH replication = {'class': 'NetworkTopologyStrategy', 'dc1': 3};

USE shoutter;

-- Table des comptes (2.5)
CREATE TABLE IF NOT EXISTS users (
  username text PRIMARY KEY,
  display_name text,
  hero_name text,
  publisher text,
  created_at timestamp
);

-- Table des abonnements : qui ce compte suit-il ? (4.3 - R1)
CREATE TABLE IF NOT EXISTS following (
  username text,
  followed text,
  PRIMARY KEY ((username), followed)
);

-- Table des abonnés : qui suit ce compte ? (4.3 - R2)
CREATE TABLE IF NOT EXISTS followers (
  username text,
  follower text,
  PRIMARY KEY ((username), follower)
);

-- Table des shouts par utilisateur et par mois (4.3 - R3)
CREATE TABLE IF NOT EXISTS shouts_by_user (
  username text,
  month text,
  shout_id timeuuid,
  body text,
  PRIMARY KEY ((username, month), shout_id)
) WITH CLUSTERING ORDER BY (shout_id DESC);
