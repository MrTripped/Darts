# Fléchettes, appli iPhone

Parties en 501 / 301 / 701 (double ou simple out), suggestions de finish, annonce vocale,
tournois (élimination directe ou poules + phase finale automatique) répartis sur les cibles disponibles,
stats par joueur, arbitrage par QR code depuis le téléphone des joueurs et page publique des tournois en cours.
Les parties et les tournois « sur ce téléphone » marchent sans Internet ; les tournois « en ligne »
sont enregistrés sur Firebase et continuent même quand ton iPhone est éteint.

## 1. Installer avec un Mac (le plus simple)

1. Installe Xcode (Mac App Store), version 16 ou plus récente.
2. Ouvre `Flechettes.xcodeproj`.
3. Xcode › Réglages › Comptes : ajoute ton identifiant Apple.
4. Clique sur le projet **Flechettes** › cible **Flechettes** › onglet **Signing & Capabilities** ›
   **Team** : choisis ton nom (Personal Team).
   Si Xcode dit que l'identifiant de l'appli est déjà pris, change le **Bundle Identifier**
   (par exemple `fr.tonnom.flechettes`).
5. Branche l'iPhone, sélectionne-le en haut de la fenêtre Xcode, puis clique sur ▶︎ (⌘R).
6. La première fois, sur l'iPhone :
   - Réglages › Confidentialité et sécurité › **Mode développeur** : active-le (l'iPhone redémarre).
   - Réglages › Général › **VPN et gestion de l'appareil** : fais confiance à ton profil développeur.

Avec un compte Apple gratuit, l'appli expire au bout de 7 jours : rebranche l'iPhone et relance
depuis Xcode, tes joueurs et tes stats sont conservés. Avec un compte développeur payant, elle dure un an.

## 2. Sortir une IPA (sur un Mac)

```
./build_ipa.sh
```

Le fichier `build/Flechettes.ipa` (non signé) est créé. Installe-le avec **Sideloadly** ou **AltStore**,
qui le signent avec ton identifiant Apple. Réinstalle toujours avec le même identifiant d'appli
pour garder les données.

## 3. Sans Mac : GitHub Actions + Sideloadly

1. Crée un dépôt GitHub et envoie-y tout ce dossier (y compris `.github/workflows/build-ipa.yml`).
2. Onglet **Actions** › **Construire l'IPA et publier la page** › **Run workflow**.
3. Après quelques minutes, télécharge un des artefacts **Flechettes-ipa-…** (un zip qui contient `Flechettes.ipa`).
4. Installe l'IPA avec **Sideloadly** (Windows ou Mac) et ton identifiant Apple.

En dépôt public, la compilation est gratuite. En dépôt privé, elle consomme ton quota de minutes
gratuites (les machines macOS en consomment davantage).

## Tournois en ligne (Firebase)

À la création d'un tournoi, la case **Tournoi en ligne** est cochée : le tournoi est enregistré sur
Firebase (projet `darts-737ae`) et ne dépend plus de ton téléphone.

- Bouton **QR codes et page publique** : un QR code par cible, à donner aux joueurs, plus les QR de la
  page publique.
- Les joueurs scannent le QR de leur cible : la page s'ouvre sur `https://mrtripped.github.io/Darts/`.
  Ils comptent leur match, ou saisissent le résultat s'ils ont joué sans compter. Le tableau avance tout
  seul, la phase finale se lance seule après les poules, et le match suivant s'affiche sur la cible.
  Ton téléphone peut être éteint, il leur faut juste du réseau (4G ou n'importe quel Wi-Fi).
- **Page publique** : `https://mrtripped.github.io/Darts/#live` liste les tournois en cours (et ceux
  terminés dans la semaine). Chaque tournoi a sa page en direct (cibles, scores restants, poules,
  tableau, stats). Tout le monde peut la consulter, personne ne peut y modifier les scores.
- **Sécurité** : la lecture est publique. Pour modifier un tournoi, il faut la clé contenue dans les QR
  codes des cibles ; c'est vérifié par les règles de la base (`firebase-rules.json`, à coller dans
  Realtime Database › Règles). La configuration `Flechettes/web/firebase-config.js` n'est pas secrète,
  Firebase est conçu pour qu'elle soit publique.
- Tu peux aussi gérer un tournoi en ligne depuis l'appli quand tu es là (compter un match, saisir un
  résultat, changer le nombre de cibles) : tout se met à jour partout en direct.
- Le plan gratuit de Firebase suffit pour un club (de l'ordre de 100 connexions simultanées).

## Tournoi sur ce téléphone (sans Internet) : arbitrage en Wi-Fi

Décoche **Tournoi en ligne** pour un tournoi gardé uniquement sur ton iPhone. Le bouton **QR codes
d'arbitrage** affiche alors un QR par cible servi directement par ton téléphone : les joueurs doivent
être sur le même Wi-Fi que toi (ou sur ton partage de connexion), et l'appli doit rester ouverte au
premier plan. La première fois, iOS demande l'accès au réseau local : réponds **Autoriser**. Pour une
partie hors tournoi, bouton **QR arbitrage** dans l'écran de la partie (même principe).

Dans tous les cas, si deux appareils saisissent en même temps sur le même match, le second est prévenu
et voit le score à jour.

### Publication de la page des joueurs

GitHub Pages doit être activé une fois : **Settings › Pages › Source : GitHub Actions**. Ensuite,
chaque envoi sur `main` compile l'IPA et met la page à jour automatiquement.

## Contenu du projet

- `Flechettes/web/index.html` : toute l'appli (interface, règles du jeu, tournois, stats, pages d'arbitrage et page publique).
- `Flechettes/web/firebase-config.js` : configuration Firebase (publique) ; `firebase-rules.json` : règles de la base.
- `Flechettes/WebAppView.swift` : affichage plein écran + pont natif (sauvegarde, voix, QR codes, copie).
- `Flechettes/LocalServer.swift` : mini serveur HTTP local (port 8501) pour l'arbitrage en Wi-Fi.
- `.github/workflows/build-ipa.yml` : compile l'IPA sur un Mac de GitHub et publie la page des joueurs.
- Les données sont dans `flechettes.json` (dossier de l'appli, inclus dans la sauvegarde iCloud de l'iPhone).
- Pour déboguer : Safari sur Mac › Développement › ton iPhone › Fléchettes.
