# Fléchettes, appli iPhone

Parties en 501 / 301 / 701 (double ou simple out), suggestions de finish, annonce vocale,
tournois (élimination directe ou poules + phase finale) répartis sur les cibles disponibles,
stats par joueur, et arbitrage par QR code depuis le téléphone des joueurs.
Tout fonctionne hors ligne, les données restent sur l'iPhone.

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

## Arbitrage par QR code

Dans un tournoi, bouton **QR codes d'arbitrage** : un QR code par cible. Les joueurs le scannent avec
l'appareil photo, la page s'ouvre dans leur navigateur (rien à installer), ils comptent leur match
eux-mêmes et les scores arrivent en direct sur ton téléphone. À la fin, **Match suivant sur la cible**
affiche le match suivant attribué à cette cible. Pour une partie hors tournoi : bouton **QR arbitrage**
dans l'écran de la partie.

Deux modes, au choix en haut de l'écran des QR codes :

- **Par Internet** (par défaut) : la page des joueurs est publiée sur GitHub Pages
  (`https://mrtripped.github.io/Darts/`) et les scores passent par un relais MQTT public gratuit
  (`broker.emqx.io`). Il faut juste du réseau (4G ou n'importe quel Wi-Fi) sur ton téléphone et sur
  ceux des joueurs. Les messages sont chiffrés avec la clé contenue dans le QR code : le relais ne voit
  passer que des données illisibles, et sans le QR personne ne peut lire ni modifier les scores.
  Le relais public est gratuit mais sans garantie ; tu peux mettre le tien (Mosquitto avec WebSocket
  sécurisé, par exemple sur ton serveur) dans **Réglages du relais**.
- **Même Wi-Fi** : la page vient directement de ton téléphone. Les joueurs doivent être sur le même
  Wi-Fi (ou sur ton partage de connexion). La première fois, iOS demande l'accès au réseau local :
  réponds **Autoriser**.

Dans les deux cas, garde l'appli ouverte au premier plan pendant le tournoi (l'écran reste allumé tout
seul ; branche le téléphone si ça dure). Si deux appareils saisissent en même temps sur le même match,
le second est prévenu et voit le score à jour.

### Mise en ligne de la page des joueurs (une seule fois)

Dans le dépôt GitHub : **Settings › Pages › Source : GitHub Actions**. Ensuite, chaque envoi sur `main`
compile l'IPA et met la page à jour automatiquement.

## Contenu du projet

- `Flechettes/web/index.html` : toute l'appli (interface, règles, tournois, stats, page d'arbitrage).
- `Flechettes/WebAppView.swift` : affichage plein écran + pont natif (sauvegarde, voix, QR codes, copie).
- `Flechettes/LocalServer.swift` : mini serveur HTTP local (port 8501) pour l'arbitrage en Wi-Fi.
- `.github/workflows/build-ipa.yml` : compile l'IPA sur un Mac de GitHub et publie la page des joueurs.
- Les données sont dans `flechettes.json` (dossier de l'appli, inclus dans la sauvegarde iCloud de l'iPhone).
- Pour déboguer : Safari sur Mac › Développement › ton iPhone › Fléchettes.
