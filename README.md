# Récup v2 : récupération, performance et coach IA avec la Polar H10

**Suivi 24 h/24 avec la ceinture**
- **Forme du matin (1 à 100)**, **Résilience**, VFC nocturne, FC au repos, sommeil, charge d'entraînement (TRIMP), minutes actives, réponses du corps, VO2max estimée chaque nuit.
- Chaque indicateur a son graphique interactif **7 j · 1 mois · 3 mois · 6 mois · 1 an** (glisse le doigt sur la courbe pour lire une valeur), avec moyenne, min, max et tendance par semaine.
- Alertes de coupure de signal et alerte de sécurité si l'app ou la ceinture s'arrête.

**Coach IA (Apple Intelligence, sur l'iPhone)**
- Récaps **jour, semaine, mois, trimestre, semestre, année**, générés par le modèle d'Apple directement sur ton iPhone : gratuit, hors ligne, tes données ne sortent pas du téléphone.
- Le récap du jour se crée tout seul à l'ouverture de l'app, celui de la semaine chaque lundi.
- Active Apple Intelligence : Réglages iPhone › Apple Intelligence et Siri.

**Tests physiques** (onglet Tests)
| Qualité | Tests | Mesure |
|---|---|---|
| Détente | CMJ, squat jump, saut avec élan | Ceinture à 200 Hz (temps de vol), vidéo ralentie 240 i/s, ou saisie |
| Explosivité | Drop jump (RSI), **profil force-vitesse en saut** (F0, V0, Pmax, pente, pente optimale, déficit FVimb) | Squat jumps avec sac à dos lesté |
| Vitesse | Sprint 30 m + **profil force-vitesse horizontal** | Vidéo ralentie ou chronos |
| Cardio & VO2max | Ruffier-Dickson (automatique avec la ceinture), Cooper 12 min | Ceinture |
| Décélération | Test de freinage (m/s² et g), conversion élan → hauteur | Vidéo ralentie |

> Ce sont des indicateurs de forme pour le sport, pas un outil médical.

### Avant le premier test : Réglages › Corps
Renseigne ton poids, ta taille, ta **longueur de jambe** (du haut de l'os de la hanche au bout des orteils, pied tendu) et ta **hauteur accroupi à 90°** (même point de la hanche jusqu'au sol). Le profil force-vitesse en dépend directement.

---

## 1. Mettre le code sur GitHub (une seule fois, sur ton PC)

1. Crée un compte gratuit sur **github.com**.
2. En haut à droite : **+ › New repository**. Nom : `recup`. Choisis **Public** (les compilations sur Mac sont alors gratuites sans limite ; en privé, tu n'as qu'un petit quota de minutes Mac par mois). Ne coche rien d'autre, puis **Create repository**.
3. Sur la page du dépôt vide, clique sur **uploading an existing file**.
4. Dézippe `Recup.zip` sur ton PC, ouvre le dossier `PolarRecup`, sélectionne **tout son contenu** (y compris le dossier `.github`) et glisse-le dans la page. Clique sur **Commit changes**.
5. Vérifie que le dépôt contient bien `.github/workflows/build.yml`. Si ce dossier manque, fais **Add file › Create new file**, tape exactement `.github/workflows/build.yml` comme nom, colle le contenu du fichier `build.yml`, puis **Commit changes**.

## 2. Laisser GitHub compiler l'app

1. Va dans l'onglet **Actions** du dépôt. La compilation « Construire l'app iPhone » démarre toute seule (environ 10 minutes).
2. **Coche verte** : c'est bon. Va dans **Releases** (colonne de droite de la page d'accueil du dépôt) › « Récup – dernière version » › tu y trouves `Recup.ipa`.
3. **Croix rouge** : clique sur la compilation ratée. Le résumé affiche les erreurs : copie-les et envoie-les à Claude pour qu'il corrige le code.

Pour relancer une compilation à la main : **Actions › Construire l'app iPhone › Run workflow**.

## 3. Installer SideStore (une seule fois)

Suis le guide officiel sur **docs.sidestore.io** (section installation sous Windows). Il t'installe SideStore et sa petite app VPN locale. L'ordinateur n'est utile que pour cette étape.

Sur l'iPhone, active aussi **Réglages › Confidentialité et sécurité › Mode développeur**, puis redémarre quand l'iPhone le demande.

## 4. Installer Récup

1. Sur l'iPhone, ouvre la page **Releases** du dépôt dans Safari et télécharge `Recup.ipa`. Il arrive dans Fichiers › Téléchargements.
2. Ouvre **SideStore › My Apps › +** et choisis `Recup.ipa`.
3. Ouvre Récup, accepte le **Bluetooth** et les **notifications**.
4. Mouille les électrodes de la sangle, mets la ceinture, puis **Réglages › Rechercher une ceinture** et touche ta H10.
5. Pour être réveillé la nuit par les alertes : **Réglages iPhone › Concentration › Sommeil › Apps › ajoute Récup** (fais pareil pour « Ne pas déranger »).
6. Dans **Réglages › Profil**, renseigne ton âge, ton sexe et ton objectif de sommeil.
7. Dans **Réglages › Sauvegarde automatique**, choisis un dossier dans iCloud Drive.

## 5. Le renouvellement chaque semaine

Avec un identifiant Apple gratuit, la signature dure **7 jours**.

- Dans SideStore, active le renouvellement automatique et laisse son VPN local allumé.
- Plus sûr : app **Raccourcis › Automatisation › Heure de la journée (12:00, tous les jours) › SideStore « Refresh All »**. À midi, ça ne coupe jamais ta mesure de la nuit.
- Récup te prévient 2 jours puis 6 heures avant l'expiration.
- Après un renouvellement, iOS ferme Récup. Tu reçois au bout de 5 minutes l'alerte « Surveillance interrompue » : ouvre simplement l'app.

Le renouvellement **ne supprime aucune donnée**. Ne supprime jamais l'app toi-même.

## 6. Mettre à jour l'app

Quand Claude te donne une nouvelle version, dézippe-la et glisse tout le contenu du dossier `PolarRecup` dans ton dépôt (**Add file › Upload files**). Les fichiers existants sont remplacés. La compilation repart toute seule. Installe ensuite le nouveau `Recup.ipa` par-dessus dans SideStore : tes données sont conservées.

---

## Comment ça marche (résumé technique)

| Élément | Méthode |
|---|---|
| Connexion | SDK officiel Polar BLE 9.1.0 : FC, intervalles RR, accéléromètre 25 Hz |
| Battements parasites | Rejet des RR hors 300 à 2000 ms ou à plus de 25 % de la médiane des 7 derniers |
| Alerte « Signal perdu » | Notification programmée à l'avance et repoussée à chaque battement propre. Délai réglable, 60 s par défaut |
| Alerte « Surveillance interrompue » | Pareil, repoussée à chaque paquet reçu : se déclenche si l'app ou le Bluetooth s'arrête plus de 5 min |
| Sommeil | Plus longue période allongé et immobile entre 18 h et 14 h (direction « debout » apprise pendant la marche) |
| VFC nocturne | Médiane des RMSSD sur 5 minutes pendant les 4 premières heures de sommeil |
| FC au repos | Moyenne sur 30 minutes la plus basse de la nuit |
| Forme du matin | 65 + 13 × z(ln VFC) − 8 × z(FC repos) + 30 × (sommeil/objectif − 1), bornée de 1 à 100, normale calculée sur jusqu'à 60 nuits |
| Charge | TRIMP de Banister à la minute (FC max = 208 − 0,7 × âge, sauf si tu la renseignes) |
| Réponse du corps | 3 minutes immobile avec FC ≥ FC repos + 20 et VFC < 70 % de la VFC nocturne |

### Fichiers de données (Fichiers › Sur mon iPhone › Récup › Donnees)

- `AAAA-MM-JJ/battements.csv` : chaque battement (heure, RR en ms, valide)
- `AAAA-MM-JJ/minutes.csv` : chaque minute (FC, données VFC, activité, posture)
- `AAAA-MM-JJ/reponses.csv` : réponses du corps détectées
- `nuits.json` : résumé de chaque nuit
