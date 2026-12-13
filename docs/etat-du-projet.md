# Où en est Frames

*Mis à jour le 13 décembre 2026, à la sortie de la 1.5.*

Ce document dit où en est le logiciel : ce qui est fini, ce qui est en cours ou en pause, les problèmes connus et la direction qu'on veut prendre. Il est là pour que n'importe qui (Lee, Enzo, ou quelqu'un qui découvre le projet) puisse reprendre le travail sans avoir à demander.

## En une minute

| | État |
|---|---|
| **Mac** (SwiftUI) | Complet, version 1.5 |
| **Windows** (Electron) | Complet, version 1.5, au même niveau que le Mac |
| **Android** (Capacitor) | Premier aperçu, à tester. Il manque des morceaux |
| **Synchro entre appareils** | **En pause.** Le code existe et marche en test, il n'est pas dans la 1.5 |
| **Site web** | Prêt dans `site/`, publié par GitHub Pages depuis ce dépôt |

## L'esprit du projet

Frames est un espace de travail calme pour la partie visuelle d'un projet : moodboards, storyboards, palettes, typographie, cartes mentales et notes. Quelques principes guident les choix :

- **Hors ligne d'abord, pas de compte, pas de pistage.** Tes projets restent sur ta machine. Frames ne va en ligne que pour naviguer, lire une vidéo en ligne ou chercher une mise à jour.
- **Les deux apps au même niveau.** Une fonction qui arrive d'un côté arrive aussi de l'autre. `windows/PARITY.md` suit les écarts.
- **Un seul format de fichier** (`docs/file-format.md`), que les deux apps lisent et écrivent. Un projet fait sur Mac s'ouvre sur Windows et inversement, et les anciennes versions restent lisibles.
- **Simple à l'écran.** Peu de boutons, une couleur d'accent, les commandes sélectionnées remplies avec l'accent et sans contour.
- **Pas à vendre**, même par son auteur ([licence](../LICENSE)).

## Ce qui est arrivé dans la 1.5

Le détail est dans [RELEASE_NOTES.md](../RELEASE_NOTES.md). Les grandes lignes : cartes mentales, notes en Markdown reliées aux planches, fenêtre découpée en zones avec des dispositions enregistrées, navigateur avec onglets, YouTube et GifCities, vidéos YouTube sur les planches, GIF animés, copier-coller, glisser entre zones, thème noir, fenêtre au premier plan, visite guidée, et la mise à jour automatique avec son point orange.

La plupart de ces fonctions sont nées sur le Mac puis ont été portées sur Windows (ou l'inverse) pour que la 1.5 soit identique des deux côtés.

## Chantiers en cours

### 1. Synchro entre appareils (en pause)

**L'intention.** Garder la même bibliothèque sur plusieurs appareils (Mac, PC, plus tard téléphone) **sans serveur, sans compte et sans internet**. Les appareils se parlent directement, sur le même Wi-Fi ou en Bluetooth. Les petites modifications passent partout ; les fichiers lourds (images, vidéos) seulement sur le Wi-Fi local. En attendant qu'un fichier arrive, on montre l'image en ligne d'origine, sinon une miniature envoyée en Bluetooth, sinon un lien vers la source.

**Comment c'est construit.**
- Un document [Automerge](https://automerge.org) (un CRDT : chaque appareil peut modifier hors ligne et les modifications se fusionnent sans conflit) tenu à côté de `library.json`, qui reste le fichier de référence.
- Les éléments sont rangés par identifiant, avec des clés d'ordre fractionnaires pour que deux appareils puissent insérer au même endroit.
- Ce qui ne concerne qu'un appareil (sélection, zoom, onglets ouverts) reste sur cet appareil.
- Annuler ne défait que ses propres modifications, pas celles qui viennent d'un autre appareil.
- Appairage : un appareil affiche un code à 6 chiffres, l'autre le tape. Tout le trafic est chiffré (X25519 + ChaCha20).
- Réseau local par Bonjour, Bluetooth LE sur Mac (CoreBluetooth) et sur Windows (petit programme Rust, `frames-ble.exe`).
- Le protocole complet est décrit dans `docs/sync.md` sur la branche de la synchro.

**Où ça en est.** Les cinq étapes prévues sont écrites : modèle CRDT, réseau local, transfert de fichiers, Bluetooth Mac, Bluetooth Windows. Les tests automatiques passent et l'échange Mac ↔ Windows marche en réseau local (fichiers identiques à l'octet dans les deux sens).

**Pourquoi en pause.**
- Elle n'a pas assez tourné sur de vrais appareils, dans la vraie interface, pour qu'on la confie aux bibliothèques des gens.
- Le Bluetooth n'a jamais été essayé entre deux vraies machines.
- Un échec de transfert sur une vingtaine d'essais n'a pas été expliqué.
- Sur Mac, Automerge et JxlCoder (JPEG XL) embarquent chacun une copie de la bibliothèque standard de Rust : la version Intel ne se lie pas avec les deux. Avec la synchro, l'app Mac ne serait plus qu'Apple silicon. Il faut résoudre ça avant de la livrer.
- Sur Windows, le Bluetooth demande de compiler du Rust dans la chaîne de build.

**Où est le code.** Sur la branche [`sync` du fork d'Enzo](https://github.com/GodJdKo/frames/tree/sync), qui contient toute la 1.5 plus la synchro. Pour reprendre : partir de cette branche, ramener ce qui a changé sur `main`, essayer à deux appareils pendant quelques jours, régler le problème Intel, puis proposer une pull request.

### 2. Android (aperçu)

Le dossier `android/` emballe l'interface Windows dans [Capacitor](https://capacitorjs.com) : même code, même format de données. Le workflow `android.yml` construit un APK à la demande (bouton *Run workflow* dans l'onglet Actions).

Ce qui marche : projets, planches, storyboards, palettes, typographie, cartes mentales, notes, zoom et déplacement à deux doigts.
Ce qui manque : le navigateur intégré, l'export PDF et vidéo, la réception de partages depuis d'autres apps, la synchro, la copie d'image dans le presse-papiers.

L'APK est signé avec une clé de debug versionnée dans le dépôt (`android/native/app/frames-debug.keystore`) pour que les mises à jour s'installent par-dessus sans perdre les données. Ne pas la changer. Une vraie clé sera nécessaire avant une publication sur un store.

### 3. iPhone / iPad

Pas commencé. L'idée est de partir du code Mac (SwiftUI), une fois la synchro stable, puisque l'intérêt d'un téléphone est surtout de retrouver sa bibliothèque.

## Problèmes connus

- **Apps non signées.** Il n'y a pas de certificat Apple ou Microsoft payant : macOS et Windows demandent une confirmation au premier lancement (expliqué dans le README).
- **Tests Mac sans Xcode.** `swift test` a besoin de XCTest, qui n'est pas dans les seuls outils en ligne de commande. Sans Xcode, on compte sur la compilation de GitHub.
- **Compilateur de GitHub plus strict.** Le Mac de GitHub (macOS 15) abandonne sur les vues SwiftUI trop longues à analyser : garder les `body` courts et sortir les gros morceaux dans des vues séparées.
- **Fichiers dont le nom ne diffère que par la casse.** Ça passe sous Linux et sur un Mac sensible à la casse, mais ça casse la compilation Windows (c'est déjà arrivé avec `areas.ts` / `Areas.tsx`).
- **Fenêtre noire sur Windows.** Vue une fois sur un PC après l'ouverture d'une carte mentale, jamais reproduite. Depuis, une vue qui plante affiche son erreur au lieu d'une fenêtre vide, et les erreurs sont écrites dans `errors.log` dans le dossier de données. Si ça revient, ce fichier dira ce qui se passe.
- **Vidéos Pinterest et YouTube.** Elles dépendent de la façon dont ces sites servent leurs pages et peuvent casser du jour au lendemain. Sur Mac, une erreur 403 de `yt-dlp` veut presque toujours dire qu'il faut le mettre à jour.
- **Première pull request d'un contributeur.** GitHub attend qu'un mainteneur clique sur *Approve and run* avant de lancer la compilation. C'est normal.

## Comment on travaille

- `main` sur `fuckofflee/frames` est ce que tout le monde télécharge. On y arrive par pull request depuis un fork (voir *Faire vos modifs* dans le README).
- Une version se publie en poussant un tag `vX.Y.Z` : GitHub compile les deux apps et les met sur la page des versions, avec `RELEASE_NOTES.md` comme texte. Les apps installées voient la nouvelle version et proposent de se mettre à jour.
- Toute nouvelle phrase de l'interface va dans `docs/translations.txt` (cinq langues), puis `node windows/scripts/translations.mjs`.
- Pour essayer sans toucher à sa vraie bibliothèque : `FRAMES_DATA_DIR` vers un dossier de test.
- Les builds ne tournent sur `push` que dans `fuckofflee/frames`, pour que les forks ne reçoivent pas de mails d'échec.

## La suite, dans l'ordre

1. Publier la 1.5 (tag `v1.5.0`) et recueillir les retours via les formulaires du README et du site.
2. Reprendre la synchro : essais réels Mac ↔ PC en Wi-Fi puis en Bluetooth, régler le lien Intel, puis la proposer.
3. Compléter Android (navigateur, export, partage), puis la synchro sur Android.
4. Penser à l'iPhone et l'iPad.
