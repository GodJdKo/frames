<p align="center">
  <img src="mac/Resources/logo.png" width="120" alt="Logo de Frames">
</p>

<h1 align="center">Frames</h1>

<p align="center">
  Un espace de travail calme et minimaliste pour la partie visuelle d’un projet :<br>
  <b>moodboards, storyboards, palettes de couleurs et typographie</b> au même endroit. Pour Mac et Windows.
</p>

<p align="center">
  <a href="https://github.com/fuckofflee/frames/releases/latest/download/Frames-Mac.zip"><img src="docs/images/download-mac-fr.svg" width="270" alt="Télécharger Frames pour Mac"></a>
  &nbsp;&nbsp;
  <a href="https://github.com/fuckofflee/frames/releases/latest/download/Frames-Windows-Setup.exe"><img src="docs/images/download-windows-fr.svg" width="270" alt="Télécharger Frames pour Windows"></a>
</p>

<p align="center">
  <a href="https://fuckofflee.github.io/frames/fr.html">Site web</a> ·
  <a href="#donnez-nous-votre-avis">Donner son avis</a> ·
  <a href="#pour-les-développeurs">Pour les développeurs</a>
</p>

<p align="center"><a href="README.md">English</a> · <b>Français</b></p>

<p align="center"><sub>Version 1.5.1 · <a href="#nouveau-dans-la-151">Nouveautés</a> · <a href="docs/etat-du-projet.md">Où en est le projet</a></sub></p>

![Recherche ouverte à droite d’un moodboard, montrant des estampes japonaises sur le site d’un musée](docs/images/browse.png)

Gratuit, sans compte, fonctionne hors ligne. Vos projets restent sur votre ordinateur.

**Sommaire**

- [Télécharger](#télécharger)
- [Nouveau dans la 1.5.1](#nouveau-dans-la-151)
- [Aperçu](#aperçu)
- [Premiers pas](#premiers-pas)
- [Ce que vous pouvez faire](#ce-que-vous-pouvez-faire)
- [Raccourcis](#raccourcis)
- [Vos fichiers](#vos-fichiers)
- [Donnez-nous votre avis](#donnez-nous-votre-avis)
- [Pour les développeurs](#pour-les-développeurs) : [lancer l’app](#lancer-lapp), [organisation du code](#organisation-du-code), [faire vos modifs](#faire-vos-modifs), [ce qui rejoint main](#ce-qui-rejoint-main)
- [Où en est le projet](#où-en-est-le-projet)
- [Licence](#licence) · [Logiciels tiers](#logiciels-tiers)

---

# Pour tout le monde

## Télécharger

| | | |
|---|---|---|
| **Mac** (macOS 14 ou plus récent) | [**⬇ Télécharger pour Mac**](https://github.com/fuckofflee/frames/releases/latest/download/Frames-Mac.zip) | Apple silicon et Intel |
| **Windows** (10 ou 11) | [**⬇ Télécharger pour Windows**](https://github.com/fuckofflee/frames/releases/latest/download/Frames-Windows-Setup.exe) | Programme d’installation 64 bits |

Frames est fait par des personnes, pas par une entreprise : il n’est donc pas signé avec un certificat payant d’Apple ou de Microsoft. Votre ordinateur demande une confirmation à la première ouverture :

- **Mac :** décompressez, placez Frames dans Applications et ouvrez-le. Quand macOS le bloque, allez dans **Réglages Système › Confidentialité et sécurité** et choisissez **Ouvrir quand même**.
- **Windows :** lancez le programme d’installation. Si « Windows a protégé votre ordinateur » apparaît, choisissez **Informations complémentaires**, puis **Exécuter quand même**.

Ensuite, Frames se tient à jour tout seul : quand une nouvelle version est prête, un petit point orange apparaît sur le bouton des réglages, et il demande avant d’installer. Vos projets sont conservés.

## Nouveau dans la 1.5.1

- **Un menu Disposition** à la place des onglets au-dessus de l’espace de travail : cinq dispositions de base, plus les vôtres. Il est dans la barre des menus sur Mac et sous le logo Frames sous Windows.
- **Un seul menu par zone** pour ses sections, les notes, Recherche et **Ajouter une section**.
- **Glissez une zone** par sa barre du haut sur une autre pour les échanger.
- **Recherche** a son propre bouton, s’ouvre à droite et peut être **verrouillée** en place.
- Corrections : les boutons de fenêtre sont de retour sur Mac, les réglages tiennent à l’écran et le texte sélectionné est lisible.

La liste complète est dans les [notes de version](RELEASE_NOTES.md) (en anglais).

## Nouveau dans la 1.5

La plus grosse mise à jour depuis la sortie de Frames. Les deux apps font maintenant les mêmes choses.

- 🧠 **Cartes mentales** sur Mac et Windows : des idées qui partent du centre, des images accrochées, des groupes encadrés, des branches repliables.
- 📝 **Notes** en Markdown à côté de vos planches. Reliez un mot à une image, une section ou une autre note, ou déposez quelque chose sur une note pour le relier. Enregistrez une note en fichier `.md`.
- 🪟 **Découpez la fenêtre en zones**, comme dans Blender : chaque zone affiche une planche, vos notes ou Recherche. Gardez les dispositions qui vous plaisent.
- 🌐 **Un meilleur navigateur** : onglets, YouTube, GifCities, vidéos et carrousels Pinterest. Ce que vous ajoutez arrive sur la dernière planche cliquée.
- ▶️ **YouTube sur vos planches** : les vidéos se lisent sur place et vous pouvez capturer une image.
- 🎞 **Les GIF restent animés**, et sur Mac les images sont stockées en JPEG XL pour prendre moins de place.
- ✂️ **Copier, couper, coller** des éléments, copier une image, en enregistrer une copie, ouvrir sa page d’origine. Glissez des éléments d’une zone à l’autre.
- 🎨 Copiez les couleurs d’une palette en liste ou en CSS. Prenez des couleurs n’importe où sur l’écran.
- 🖤 **Thème noir**, un nouveau logo, et **fenêtre toujours au premier plan** avec un curseur d’opacité.
- 👋 **Une courte visite guidée** au premier lancement (Aide › Afficher la visite pour la revoir), et un point orange sur Réglages quand une mise à jour attend.

## Aperçu

### Cherchez sans quitter votre planche
Parcourez Are.na, Pinterest ou n’importe quel site directement dans Frames, avec le bouton **Recherche**. Glissez une image sur votre planche, ou cliquez sur le **+** qui apparaît dessus. Plus de dossier de téléchargements à trier.

### Carte mentale
Faites partir des idées d’une idée centrale. L’espacement est automatique, chaque branche garde sa couleur, et vous pouvez accrocher des images à une idée, encadrer des groupes et replier des branches.

![Une carte mentale avec quatre branches de couleur, certaines terminées par des images](docs/images/mindmap.png)

### Notes
Écrivez en Markdown à côté de vos planches. Reliez un mot à une section, une image ou une autre note, placez une image dans le texte et cochez une liste.

![Une note avec un titre, des liens vers d’autres sections et une image, ouverte à côté d’un moodboard](docs/images/notes.png)

### Moodboard
Déposez ou collez des images et des vidéos, déplacez-les librement, ajoutez du texte, des notes, des pastilles de couleur et des croquis.

![Un moodboard avec des images, une ligne de texte et quatre pastilles de couleur](docs/images/moodboard.png)

### Storyboard
Des vignettes dans l’ordre, regroupées en scènes, chacune avec une description, une valeur de plan, un objectif et un mouvement. Présentez-le ou exportez-le en vidéo.

![Un storyboard avec deux scènes de trois plans chacune](docs/images/storyboard.png)

### Palette de couleurs
Des couleurs rangées dans des catégories que vous nommez. Prélevez-en une n’importe où à l’écran, ou extrayez-les d’une image.

![Une palette de couleurs avec trois catégories](docs/images/palette.png)

### Typographie
Comparez des polices côte à côte avec votre propre texte d’exemple.

![Quatre polices présentées avec un texte d’exemple](docs/images/typography.png)

<details>
<summary><sub>À propos de ces images</sub></summary>

<sub>Les captures viennent de l’application Windows. L’application Mac a la même disposition.</sub>

<sub>Les œuvres visibles dans les captures sont dans le domaine public (CC0), issues du [Cleveland Museum of Art](https://www.clevelandart.org/open-access) : [Wearing Blanket](https://clevelandart.org/art/1921.560) ; [Charles Sheeler, Church Street El](https://clevelandart.org/art/1977.43) ; [Odilon Redon, Vase de fleurs](https://clevelandart.org/art/1958.46) ; [Theo van Rysselberghe, affiche pour la galerie Lembrée](https://clevelandart.org/art/1968.257) ; [Piet Mondrian, Composition avec rouge, jaune et bleu](https://clevelandart.org/art/1967.215) ; [Henri de Toulouse-Lautrec, May Milton](https://clevelandart.org/art/1952.10) ; [Fourth-Phase Chief Blanket Style Rug](https://clevelandart.org/art/1937.903) ; [Louis Comfort Tiffany, Vase](https://clevelandart.org/art/1997.304) ; [Utagawa Hiroshige, Neige du soir à Kambara](https://clevelandart.org/art/1985.317) ; [Tunic Fragments with Bird-Headed Creature](https://clevelandart.org/art/2005.53) ; [Georgia O'Keeffe, Morning Glory with Black](https://clevelandart.org/art/1958.42). Les estampes affichées dans Recherche sont d’Utagawa Hiroshige, présentées sur le site du Cleveland Museum of Art.</sub>
</details>

## Premiers pas

1. Ouvrez Frames. Cliquez sur **Nouveau projet** dans la barre latérale et donnez-lui un nom.
2. Un projet commence par un moodboard. Cliquez sur **+** pour ajouter un storyboard, une palette de couleurs ou une planche typographique ou une carte mentale.
3. Glissez des images ou des vidéos de votre ordinateur sur une planche.
4. Cliquez sur **Recherche** pour explorer Are.na, Pinterest ou n’importe quel site à côté de votre planche, et glissez-y ce qui vous plaît.
5. Utilisez le bouton de partage pour exporter.

## Ce que vous pouvez faire

| | |
|---|---|
| **Chercher des références** | Are.na et Pinterest intégrés, onglets de navigation, et **Ajouter un site web…** garde tout autre site dans le même menu |
| **Moodboard** | Aligner, grouper, ranger, recadrer, faire pivoter, annoter et dessiner |
| **Storyboard** | Réordonner par glisser-déposer, titres de scène, vignettes vierges à dessiner, bande-son, présentation |
| **Carte mentale** | Faire partir des idées du centre, y accrocher des images, encadrer des groupes, replier des branches |
| **Notes** | Écrire en Markdown à côté de vos planches, relier des mots à une image, une section ou une autre note, enregistrer une note en Markdown |
| **Votre disposition** | Diviser la fenêtre en zones, choisir ce que chacune affiche, les glisser pour les échanger, choisir ou enregistrer des dispositions dans le menu Disposition |
| **Vidéo** | Lire et recadrer des vidéos sur les planches ; les liens YouTube se lisent sur place et vous pouvez en capturer une image |
| **Exporter** | Moodboard en PNG, storyboard en PDF ou MP4, liste des plans en CSV, projet entier en dossier de présentation |
| **Organiser** | Recherche dans tous les projets, mots-clés et sources, modèles, copier, coller ou glisser entre planches et zones |
| **Protéger votre travail** | Une sauvegarde automatique par jour, et des fichiers de projet à envoyer à quelqu’un d’autre |
| **Personnaliser** | Clair, sombre ou noir, votre couleur d’accent, une image de fond, fenêtre toujours au premier plan ; en anglais, français, espagnol, allemand ou italien |

## Raccourcis

| | Mac | Windows |
|---|---|---|
| Nouveau projet | ⌘N | Ctrl+N |
| Nouvelle section | ⌘T | Ctrl+T |
| Rechercher dans tous les projets | ⌘F | Ctrl+F |
| Afficher ou masquer Recherche | ⇧⌘A | Ctrl+Maj+A |
| Changer de disposition | ⌘1 à ⌘9 | Ctrl+1 à Ctrl+9 |
| Afficher ou masquer la barre latérale | ⌃⌘S | Ctrl+Alt+S |
| Présenter un storyboard | ⌘↩ | Ctrl+Entrée |
| Exporter | ⌘E | Ctrl+E |
| Monter / descendre la sélection d’un plan | + / − | + / − |
| Annuler / rétablir | ⌘Z / ⇧⌘Z | Ctrl+Z / Ctrl+Maj+Z |
| Réglages | ⌘, | Ctrl+, |

## Vos fichiers

Tout reste sur votre ordinateur : `~/Library/Application Support/Frames` sur Mac, `%APPDATA%\Frames` sous Windows. Frames ne va en ligne que quand vous parcourez un site ou lisez une vidéo en ligne dedans, et pour chercher une nouvelle version.

Les deux applications utilisent le même format ([détails, en anglais](docs/file-format.md)) : un fichier `.framesproject` créé sur l’une s’ouvre sur l’autre.

Quelque chose a disparu ? **Fichier › Récupérer depuis les sauvegardes automatiques…** ramène la copie d’un jour sans rien remplacer.

## Donnez-nous votre avis

Un truc qui cloche, une idée, ou envie de montrer ce que vous avez fait ? Chaque message est lu, et une bonne partie de Frames vient de là. Écrivez en français ou en anglais.

| | |
|---|---|
| 🐛 **Ça ne marche pas** | [Signaler un problème](https://github.com/fuckofflee/frames/issues/new?template=bug.yml) |
| 💡 **J’ai une idée** | [Proposer quelque chose](https://github.com/fuckofflee/frames/issues/new?template=idea.yml) |
| 👋 **Juste un mot** | [Laisser un message](https://github.com/fuckofflee/frames/issues/new?template=hello.yml) |
| ✉️ **Pas de compte GitHub ?** | L’adresse mail est sur le [site](https://fuckofflee.github.io/frames/fr.html#guestbook) |

Les formulaires demandent un compte GitHub gratuit. Vous pouvez aussi [lire ce que les autres ont écrit](https://github.com/fuckofflee/frames/issues).

---

# Pour les développeurs

Frames, ce sont deux applications qui partagent un même format de fichier : une app SwiftUI pour Mac et une app Electron pour Windows. Vous pouvez tout modifier, garder votre propre version, et renvoyer ce qui peut servir à tout le monde.

## Lancer l’app

**Mac** (macOS 14+, Swift 5.9 ou plus récent ; Xcode conseillé) :

```bash
cd mac
./scripts/install.sh && open /Applications/Frames.app   # compiler et installer
./scripts/build_app.sh                                  # seulement compiler mac/build/Frames.app
swift test                                              # tests (XCTest demande Xcode)
open Package.swift                                      # travailler dans Xcode
```

**Windows** (Node 22) :

```bash
cd windows
npm install
npm run dev      # lancer en développement
npm test         # tests du modèle et du format de fichier
npm run dist     # installateur Windows dans release/ (sous Windows, ou via le workflow GitHub)
```

**Ne touchez pas à votre vraie bibliothèque pendant les tests.** Les deux apps lisent `FRAMES_DATA_DIR` : faites-la pointer vers un dossier de test, et une version expérimentale ne touchera jamais vos projets.

```bash
FRAMES_DATA_DIR=~/Library/Application\ Support/Frames-Dev mac/build/Frames.app/Contents/MacOS/Frames
```

Plus de détails (en anglais) : [mac/README.md](mac/README.md) · [windows/README.md](windows/README.md)

## Organisation du code

| Dossier | Contenu |
|---|---|
| `mac/Sources/FramesCore` | Modèle de données, sauvegarde, annuler, décodage d’images, calculs de disposition. Sans interface, entièrement testé |
| `mac/Sources/Frames` | L’interface Mac : barre latérale, espace de travail, moodboard, storyboard, carte mentale, notes, navigateur, réglages |
| `mac/Tests` | `swift test` |
| `windows/src/main` | Processus principal Electron : fenêtres, fichiers, mises à jour |
| `windows/src/renderer` | L’interface Windows, en React et TypeScript |
| `windows/src/shared` | Modèle et traductions de l’app Windows |
| `docs/file-format.md` | Le format `library.json` / `.framesproject` que les deux apps lisent et écrivent |
| `docs/translations.txt` | Tous les textes de l’interface en cinq langues, pour les deux apps |
| `android/` | Une première version Android : l’interface Windows dans une coque Capacitor ([détails](android/README.md)) |
| `site/` | Le site web ([comment il est fait et hébergé](site/README.md)) |
| `docs/etat-du-projet.md` | Où en est le projet : chantiers en cours, problèmes connus, la suite |
| `.github/workflows` | `build.yml` compile les deux apps ; `pages.yml` publie le site ; `android.yml` compile l’aperçu Android à la demande ; `windows-preview.yml` permet à un fork de publier ses propres versions Mac et Windows de test |

### Compilation et versions

Chaque push et chaque pull request compile les deux apps (sauf si seuls la doc, les captures, le site ou la licence changent), et les tests Mac tournent. L’app compilée est jointe au workflow : vous pouvez la télécharger et l’essayer.

Pousser une étiquette comme `v1.6.0` publie aussi les deux apps sur la [page des versions](https://github.com/fuckofflee/frames/releases). Les copies installées voient la nouvelle version et proposent la mise à jour.

## Faire vos modifs

1. **Forkez** ce dépôt ([forker ici](https://github.com/fuckofflee/frames/fork)), puis clonez votre fork :
   ```bash
   git clone https://github.com/VOTRE-NOM/frames
   cd frames
   git remote add upstream https://github.com/fuckofflee/frames
   ```
2. **Une branche par modif**, à partir d’un `main` à jour :
   ```bash
   git switch main && git pull upstream main
   git switch -c ma-modif
   ```
3. **Modifiez et essayez** avec une bibliothèque de test (voir plus haut). Lancez les tests.
4. **Poussez et ouvrez une pull request** vers `fuckofflee/frames:main` :
   ```bash
   git push -u origin ma-modif
   ```
   Sur GitHub, cliquez sur **Compare & pull request** et cochez **Allow edits by maintainers**, pour que de petites retouches puissent être faites sur votre branche avant la fusion.

Votre fork vous appartient : gardez-y ce qui n’a de sens que pour vous. Pas sûr qu’une idée soit la bienvenue ? [Proposez-la d’abord](https://github.com/fuckofflee/frames/issues/new?template=idea.yml) et demandez.

## Ce qui rejoint main

`main`, c’est ce que tout le monde télécharge : elle reste calme, simple et fonctionnelle. Une pull request a le plus de chances d’être fusionnée quand elle :

- **Fait une seule chose.** Une correction ou une fonction par pull request. Plusieurs petites passent plus facilement qu’une grosse.
- **Dit ce qui change pour la personne qui utilise l’app**, avec des mots simples, et une capture avant/après ou une courte vidéo pour tout ce qui se voit.
- **Garde les deux apps au même niveau.** Une fonction d’un côté devrait arriver de l’autre, ou dire clairement qu’elle est Mac ou Windows seulement pour l’instant. Voir [windows/PARITY.md](windows/PARITY.md).
- **Ouvre toujours les anciens fichiers.** Les deux apps doivent ouvrir les projets des anciennes versions et ceux de l’autre app. Mettez à jour `docs/file-format.md` avec le format.
- **Est traduite.** Les nouveaux textes vont dans `docs/translations.txt` (les cinq langues ; une traduction approximative suffit, elle sera corrigée), puis `node windows/scripts/translations.mjs`.
- **Passe la compilation et les tests.** Pour une première contribution, le workflow attend qu’un mainteneur l’autorise, c’est normal.
- **Respecte l’esprit.** Calme, minimaliste, hors ligne d’abord, sans compte, sans pistage. Ce qui ajoute du bruit ou envoie des données quelque part a peu de chances d’être intégré, même si c’est utile.

Les grosses idées, comme un nouveau type de section, se discutent mieux dans une issue avant d’être construites.

## Où en est le projet

[docs/etat-du-projet.md](docs/etat-du-projet.md) raconte ce qui est fini, ce qui est en cours, les problèmes connus et la direction de Frames. En bref :

- **Mac et Windows** sont au même niveau dans la 1.5.
- **Android** est un premier aperçu : ça tourne, mais le navigateur, l’export PDF et vidéo et le partage depuis d’autres apps manquent encore.
- **La synchro entre vos appareils**, sans compte ni internet (Wi-Fi local et Bluetooth), est **en pause**. Elle marche en test mais n’a pas assez tourné sur de vrais appareils, donc elle n’est pas dans la 1.5. Le code est gardé sur la [branche `sync` du fork d’Enzo](https://github.com/GodJdKo/frames/tree/sync).

---

## Licence

Frames est publié sous une [version modifiée de l’Anti-Capitalist Software License (v 1.4)](LICENSE) (texte en anglais) : **personne ne peut le vendre, pas même son auteur**. Son code est disponible, mais ce n’est pas un logiciel libre au sens officiel, car tout le monde n’a pas le droit de l’utiliser.

En résumé, il s’adresse aux personnes qui travaillent pour leur propre compte, aux organismes à but non lucratif, aux établissements d’enseignement et aux organisations détenues à parts égales par leurs travailleurs, et pas aux forces de l’ordre ni à l’armée. Seul le [texte de la licence](LICENSE) fait foi.

Les copies déjà reçues sous licence MIT restent sous MIT, et les logiciels tiers conservent leur propre licence.

## Logiciels tiers

L’application **Windows** inclut [FFmpeg](https://ffmpeg.org) pour exporter les vidéos. Vous n’avez rien à installer.

- Version compilée : 6.1.1 « essentials » par [gyan.dev](https://www.gyan.dev/ffmpeg/builds/), distribuée par [ffmpeg-static](https://github.com/eugeneware/ffmpeg-static)
- Licence : [GNU General Public License, version 3](https://www.gnu.org/licenses/gpl-3.0.html). Une copie est installée à côté de `ffmpeg.exe`
- Code source : [FFmpeg au commit e38092ef93](https://github.com/FFmpeg/FFmpeg/commit/e38092ef93). Les bibliothèques de cette version sont listées dans `ffmpeg.exe.README`, installé au même endroit

Frames exécute FFmpeg comme un programme séparé. FFmpeg appartient à ses auteurs, et Frames ne leur est pas affilié.

L’application **Mac** utilise [jxl-coder-swift](https://github.com/awxkee/jxl-coder-swift) pour stocker les images en JPEG XL.
