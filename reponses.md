# Compte rendu du TP Cassandra — Shoutter

**Auteurs :** Cyril Proy Amir Madjour
**Date de réalisation :** 17/12


### Question 1 

La valeur 'dc1' : 3 veut dire qu'il a une copie des fichiers sur 3 partition. Comme le cluster comporte exactement trois nœuds dans ce datacenter, le compte batman est répliqué sur cass1, cass2 et cass3.


```sql
CREATE TABLE users (
  username text PRIMARY KEY,
  display_name text,
  hero_name text,
  publisher text,
  created_at timestamp
);

COPY users (username, display_name, hero_name, publisher, created_at)
FROM '/data/users.csv' WITH HEADER = true;

SELECT * FROM users LIMIT 10;
SELECT * FROM users WHERE username = 'batman';
SELECT username, token(username) FROM users LIMIT 10;
```


### Question 2 

Les comptes ne sont pas classés par ordre alphabétique. Cassandra applique une fonction de hachage à la clé de partition pour obtenir un token, utilisé pour répartir les partitions. Un aperçu de la table sans ordre spécifique ne garantit donc pas un classement alphabétique des pseudos.

### Question 3 

La clé de partition est username. La clé primaire est également username, car aucune colonne de clustering n’est définie : chaque partition contient une seule ligne correspondant à un utilisateur.




```sql
INSERT INTO users (username, display_name, publisher)
VALUES ('etudiant_1', 'Alice', 'Master 1');

INSERT INTO users (username, display_name)
VALUES ('etudiant_1', 'Bob');

SELECT username, display_name, publisher
FROM users WHERE username = 'etudiant_1';
```


### Question 4 

Le résultat attendu est une seule ligne, sans erreur. Le nom affiché devient Bob. La valeur de publisher reste Master 1, car le second INSERT ne modifie pas cette colonne.

### Question 5 

Ce comportement est un upsert, contraction de update et insert. L’écriture crée la ligne si sa clé est absente, ou met à jour les colonnes fournies si cette clé existe déjà.

### Inscription conditionnelle

```sql
INSERT INTO users (username, display_name)
VALUES ('etudiant_1', 'Chloe') IF NOT EXISTS;
```

### Question 6

La valeur attendue de [applied] est False. Le pseudo étant déjà utilisé, Chloé ne peut pas le récupérer et la ligne de Bob est conservée.


### Question 7

Cette opération est une transaction légère : plusieurs serveurs doivent se mettre d’accord avant d’écrire, ce qui la rend plus lente qu’une écriture normale. Elle sert par exemple à vérifier qu’un pseudo n’est pas déjà pris, mais elle est inutile pour publier un message qui possède déjà un identifiant unique.

### Question 8

En SQL, on ne peut pas ajouter deux utilisateurs avec le même pseudo si celui-ci est la clé primaire. Dans une base centralisée, cette vérification est plus simple car un seul serveur s’en charge.

### Expiration d’une donnée

```sql
INSERT INTO users (username, display_name)
VALUES ('invite_temp', 'Invite') USING TTL 60;

SELECT username, TTL(display_name)
FROM users WHERE username = 'invite_temp';
```

### Question 9

Le **TTL** (*Time To Live*) fixe une durée de vie en secondes. Un code de connexion valable dix minutes nécessite `TTL 600`. Sans TTL, l’application devrait contrôler la date d’expiration et prévoir le nettoyage des données.


### Question 10



| N° | Requête | Cassandra | SQL |
|:--:|:---|:---|:---|
| 1 | Filtre `username IN (...)` | Acceptée | Acceptée |
| 2 | Filtre sur `publisher` | Refusée | Acceptée |
| 3 | Tri global sur `created_at` | Refusée | Acceptée |
| 4 | `UPDATE` filtré par `publisher` | Refusée | Acceptée |

```sql
SELECT * FROM users WHERE username IN ('batman', 'storm');
SELECT * FROM users WHERE publisher = 'Marvel Comics';
SELECT * FROM users ORDER BY created_at DESC LIMIT 10;
UPDATE users SET publisher = 'DC' WHERE publisher = 'DC Comics';
```

| Requête | Ma prédiction avant exécution | Résultat réellement observé |
|:-------:|:------------------------------|:----------------------------|
|    1    | Acceptée                   | Acceptée                |
|    2    | Refusée                   | Refusée                 |
|    3    | Accepté                   | Refusée                 |
|    4    | Refusée                   | Refusée                 |

Avec Cassandra, les requêtes doivent respecter les chemins d’accès définis par les clés ou les index.

### Question 11

Sur plusieurs milliards de lignes réparties sur cent serveurs, un filtre non adapté pourrait imposer la lecture de nombreuses partitions, des transferts réseau importants et un tri global.


### Question 12

| Table | Je donne… (clé de partition) | Je trie par… (clustering) | PRIMARY KEY |
|:---|:---|:---|:---|
| `following` | `username` | `followed` | `((username), followed)` |
| `followers` | `username` | `follower` | `((username), follower)` |
| `shouts_by_user` | `(username, month)` | `shout_id` (ordre décroissant) | `((username, month), shout_id)` |

### 4.3. Créer les trois tables

```sql
CREATE TABLE following (
  username text,
  followed text,
  PRIMARY KEY ((username), followed)
);

CREATE TABLE followers (
  username text,
  follower text,
  PRIMARY KEY ((username), follower)
);

CREATE TABLE shouts_by_user (
  username text,
  month text,
  shout_id timeuuid,
  body text,
  PRIMARY KEY ((username, month), shout_id)
) WITH CLUSTERING ORDER BY (shout_id DESC);

DESCRIBE TABLES;
```

### 4.5. Poser les trois questions

### Question 13

```sql
-- R1 
SELECT followed FROM following WHERE username = 'storm';

-- R2 
SELECT count(*) FROM followers WHERE username = 'batman';

-- R3 
SELECT toTimestamp(shout_id), body
FROM shouts_by_user
WHERE username = 'storm' AND month = '2026-12'
LIMIT 20;
```

Comme la table `shouts_by_user` est partitionnée par `(username, month)`, la partition `'2026-12'` ne contient que les shouts publiés en décembre 2026 (ici 8). Pour en afficher 20, l'application doit interroger la partition du mois précédent (`month = '2026-11'`) avec un `LIMIT 12` (soit `20 - 8`), et ainsi de suite mois par mois en remontant dans le temps jusqu'à obtenir 20 shouts.

### 4.6. Suivre quelqu’un

### Question 14

Il faut **2 écritures**, une dans `following` et une dans `followers` :

```sql
-- Écritures
INSERT INTO following (username, followed) VALUES ('etudiant_1', 'storm');
INSERT INTO followers (username, follower) VALUES ('storm', 'etudiant_1');

-- Vérification
SELECT followed FROM following WHERE username = 'etudiant_1';
SELECT count(*) FROM followers WHERE username = 'storm';
```

On modélise les tables à partir des requêtes : une lecture doit cibler directement une clé de partition sans jointure ni filtrage coûteux. R1 cherche par celui qui suit (`following`), tandis que R2 cherche par celui qui est suivi (`followers`). On duplique donc volontairement cette relation dans deux tables (dénormalisation) pour garantir des lectures très rapides dans les deux sens.

### 4.7. Critiquer la clé d’un collègue

### Question 15

- **`PRIMARY KEY ((month), shout_id)`** : tous les shouts de tous les utilisateurs pour un même mois vont dans le **même tiroir** (une seule partition). Avec un million d’utilisateurs très actifs, cette partition devient énorme et surcharge les mêmes nœuds (point chaud / *hotspot*), sans répartir la charge sur le cluster. De plus, sans `username` dans la clé, on ne peut pas filtrer efficacement les shouts d’un seul utilisateur.
- **`PRIMARY KEY ((username), shout_id)`** : chaque utilisateur a un seul tiroir pour **tous ses shouts depuis son inscription**. Si un utilisateur publie beaucoup pendant des années, son tiroir grossit indéfiniment, ce qui finit par dégrader les performances de lecture et de stockage.
- **Pourquoi `((username, month), shout_id)` est meilleure :** on crée un tiroir par utilisateur **et** par mois. Les partitions sont réparties sur le cluster selon l’utilisateur et le mois, et leur taille reste bornée (limitée à un mois d’activité).

### Question 16

- **Nombre de followers de Batman :** **1 seul** (uniquement le dernier follower de `batman` présent dans `follows.csv`).
- **Erreur affichée par Cassandra :** **non**, aucune erreur.
- **Explication :** sans colonne de clustering (`follower`), chaque tiroir (`username`) ne peut contenir qu’un seul dossier (une seule ligne). À chaque nouvelle ligne concernant `batman` dans `follows.csv`, Cassandra effectue un *upsert* et écrase le dossier précédent au lieu d’en ajouter un nouveau.

### 5.1. Prédire

| Nœuds arrêtés | ONE (1 réponse) | QUORUM (2 réponses) | ALL (3 réponses) |
|:---|:---:|:---:|:---:|
| Aucun | oui | oui | oui |
| `cass3` | oui | oui | non |
| `cass3` et `cass2` | oui | non | non |

### Question 17

**Résultats réels observés :**

| Nœuds arrêtés | ONE (1 réponse) | QUORUM (2 réponses) | ALL (3 réponses) |
|:---|:---:|:---:|:---:|
| Aucun | oui | oui | oui |
| `cass3` | oui | oui | non |
| `cass3` et `cass2` | oui | non | non |

- **Comparaison avec les prédictions :** aucune erreur par rapport aux prédictions de la partie 5.1. Avec 3 répliques (`'dc1': 3`), `ALL` échoue dès qu’un nœud est arrêté (2 nœuds disponibles < 3 requis) et `QUORUM` échoue dès que deux nœuds sont arrêtés (1 nœud disponible < 2 requis), affichant `Cannot achieve consistency level`.
- **En `ONE` avec deux nœuds arrêtés, est-on sûr de lire la dernière valeur ?** **Non.** Seul `cass1` est joignable : si la dernière écriture n’avait pas encore été répliquée sur `cass1` avant la panne de `cass2` et `cass3`, `cass1` renverra une ancienne valeur (*stale read*).

### Question 18

- **Écriture qui réussit :** l’écriture simple (`INSERT INTO users (username, display_name) VALUES ('essai_simple', 'Essai');`) réussit, car `CONSISTENCY ONE` n’exige la confirmation que d’un seul nœud (`cass1`, qui est actif).
- **Pourquoi l’autre échoue :** l’inscription avec `IF NOT EXISTS` est une **transaction légère (LWT)** qui utilise le protocole de consensus Paxos (`SERIAL`) pour vérifier qu’aucune ligne n’existe déjà avant d’écrire. Ce consensus impose l’accord d’un **quorum** de nœuds (au moins 2 sur 3), indépendamment du niveau `CONSISTENCY ONE`. Comme `cass2` et `cass3` sont arrêtés, un seul nœud est disponible et le quorum ne peut pas être atteint.

### Question 19

- **(a) `ONE` :** on privilégie la rapidité et la disponibilité, car afficher un shout avec quelques secondes de retard n’est pas critique.
- **(b) `QUORUM` :** il faut lire la valeur la plus récente pour éviter de refuser le nouveau mot de passe ou d’accepter l’ancien.
- **(c) `ONE` :** une valeur légèrement décalée est acceptable pour un compteur, ce qui permet d’obtenir une lecture très rapide.
- **Pour (b), le choix du niveau en lecture suffit-il ?** **Non** : pour garantir une cohérence forte ($R + W > N$, soit $2 + 2 > 3$), il faut également que le changement de mot de passe ait été écrit en `QUORUM`.

### 6.1. Chercher par éditeur

```sql
CREATE INDEX users_publisher_idx ON users (publisher) USING 'sai';

SELECT * FROM users WHERE publisher = 'Marvel Comics';
```

**Pourquoi n’est-ce pas une bonne solution pour une requête très fréquente ?**  
La table `users` reste partitionnée par `username` : les comptes d’un même éditeur sont donc éparpillés sur **tous les nœuds** du cluster. Même avec un index SAI, Cassandra doit interroger **tous les nœuds** (*scatter-gather*) puis regrouper les résultats, ce qui génère beaucoup de trafic réseau et dégrade les performances à grande échelle. Pour une requête très fréquente, il vaut mieux créer une table dédiée partitionnée par `publisher` (par exemple `users_by_publisher` avec `PRIMARY KEY ((publisher), username)`).

### 6.2. Aucun maître

Dans le terminal, on arrête `cass1` puis on ouvre `cqlsh` sur `cass2` :

```powershell
docker stop cass1
docker exec -it cass2 cqlsh
```

Dans `cqlsh` sur `cass2`, on lit le compte `batman` :

```sql
USE shoutter;
SELECT * FROM users WHERE username = 'batman';
```

Puis on relance `cass1` dans le terminal :

```powershell
docker start cass1
```

**Ce que cela prouve :** Cassandra repose sur une architecture **sans maître** (*masterless* / pair-à-pair) : tous les nœuds ont le même rôle et peuvent servir de coordinateur. Même lorsque `cass1` est arrêté, `cass2` répond normalement et possède lui aussi une copie des données.

### 6.3. Voir les classeurs

```powershell
docker exec cass1 nodetool flush shoutter users
docker exec cass1 sh -c "ls /var/lib/cassandra/data/shoutter/users-*/*Data.db"
```

Après avoir ajouté un compte (par exemple `INSERT INTO users (username, display_name) VALUES ('test_flush', 'Test');`) et relancé ces deux commandes, on remarque l’apparition d’un **nouveau fichier `*Data.db`** supplémentaire sur le disque.

**Explication :** `nodetool flush` vide la mémoire (*Memtable*) sur le disque sous forme de **SSTable** (fichier `*Data.db`). Comme les SSTables sont **immuables**, Cassandra ne modifie pas les fichiers existants lors d’une nouvelle écriture : chaque *flush* crée un nouveau fichier `*Data.db` (qui sera éventuellement fusionné plus tard par la *compaction*).


