# Writes site/index.html (English) and site/fr.html (French) from one template,
# so both pages always have the same layout. Edit the text here, then run
# from the repository root: python3 site/tools/build_pages.py .
# The markup is 1999-style on purpose: tables, <center>, <font>, <marquee>.
import sys

R = sys.argv[1]
EMAIL = 'leon.martin-bergot@ensaama.net'
GH = 'https://github.com/fuckofflee/frames'
MAC = GH + '/releases/latest/download/Frames-Mac.zip'
WIN = GH + '/releases/latest/download/Frames-Windows-Setup.exe'


def page(L):
    fr = L == 'fr'
    t = lambda en, f: f if fr else en  # noqa: E731
    F = 'img/found/'
    hr = '<img src="img/glitch-bar.gif" width="640" height="12" alt=""><br>'
    rule = '<hr size="5" width="90%" color="#c4ff00" noshade>'
    return f'''<!DOCTYPE html>
<html lang="{L}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{t("~*~ FRAMES ~*~ the coolest moodboard app on the WEB!!!", "~*~ FRAMES ~*~ la meilleure app de moodboard du WEB !!!")}</title>
<meta name="description" content="{t("Frames is a free app for Mac and Windows to collect pictures, build moodboards and storyboards, and keep colours and fonts together. Everything stays on your computer.", "Frames est une application gratuite pour Mac et Windows : rassemblez des images, faites des moodboards et des storyboards, gardez couleurs et polices ensemble. Tout reste sur votre ordinateur.")}">
<link rel="icon" href="favicon.png">
<link rel="apple-touch-icon" href="img/apple-touch-icon.png">
<link rel="alternate" hreflang="{t("fr", "en")}" href="{t("fr.html", "index.html")}">
<link rel="stylesheet" href="style.css">
</head>
<body bgcolor="#000000" background="img/found/bg-metal.gif" text="#e0e0e0" link="#c4ff00" vlink="#ff66ff" alink="#ffff00">

<!-- {t("Hand-made HTML. View source all you want!", "HTML fait main. Regardez le code source autant que vous voulez !")} -->

<marquee bgcolor="#c4ff00" scrollamount="8"><font face="Courier New" color="#000000"><b>{t(
 "*** WELCOME TO THE OFFICIAL FRAMES HOMEPAGE *** FREE APP FOR MAC AND WINDOWS *** NO ACCOUNT *** NO ADS *** NO TRACKING *** SIGN THE GUESTBOOK!!! ***",
 "*** BIENVENUE SUR LA PAGE OFFICIELLE DE FRAMES *** APP GRATUITE POUR MAC ET WINDOWS *** PAS DE COMPTE *** PAS DE PUB *** PAS DE PISTAGE *** SIGNEZ LE LIVRE D'OR !!! ***")}</b></font></marquee>

<!-- {t("A solid column down the middle so the metal background stays on the sides", "Une colonne unie au milieu, le fond métal reste sur les côtés")} -->
<table class="column" width="880" align="center" border="0" cellpadding="0" cellspacing="0" bgcolor="#0c0c0c"><tr><td align="center">
<center>
<table border="0" cellpadding="4"><tr>
<td><img src="{F}pc-smoke.gif" width="72" height="96" alt=""></td>
<td><img src="{F}{t("welcome-blue.gif", "welcome-red.gif")}" alt="" width="{t("157", "128")}" height="{t("75", "98")}"></td>
<td><img src="img/logo-spin.gif" width="128" height="128" alt=""></td>
<td><img src="{F}{t("welcome-red.gif", "welcome-blue.gif")}" alt="" width="{t("128", "157")}" height="{t("98", "75")}"></td>
<td><img src="{F}crt-lightning.gif" width="160" height="128" alt=""></td>
</tr></table>

<h1 class="logo"><img src="img/logo-glitch.gif" width="600" height="130" alt="FRAMES"></h1>
<img src="{F}frames-chrome.gif" width="160" height="100" alt=""><img src="{F}eyes-ball.gif" width="120" height="120" alt=""><br>

<table border="3" bordercolor="#c4ff00" bgcolor="#000000" cellpadding="8"><tr><td align="center">
<font face="Comic Sans MS, Chalkboard SE, cursive" size="5" color="#ffff00"><b>{t("The app for the visual side of your projects!!!", "L'app pour la partie visuelle de vos projets !!!")}</b></font><br>
<font face="Times New Roman" size="4" color="#00ffff"><i>{t("Moodboards ~ Storyboards ~ Colours ~ Fonts ~ all in one place", "Moodboards ~ Storyboards ~ Couleurs ~ Polices ~ tout au même endroit")}</i></font>
</td></tr></table>

<img src="{F}new-big.gif" width="227" height="126" alt="{t("New", "Nouveau")}">
<img src="{F}cool-web-site.gif" width="272" height="138" alt="">
<img src="{F}new-boom.gif" width="100" height="100" alt=""><br>

<font face="Arial" size="2" color="#c4ff00">[ <a href="{t("fr.html", "index.html")}">{t("VERSION FRANÇAISE", "ENGLISH VERSION")}</a> ]</font>
<br><br>

<table border="3" bordercolor="#000000" cellpadding="7" cellspacing="4" bgcolor="#c4ff00">
<tr>
<td><a href="#download"><font face="Arial Black" color="#000000">{t("DOWNLOAD", "TÉLÉCHARGER")}</font></a></td>
<td><a href="#tour"><font face="Arial Black" color="#000000">{t("TOUR", "VISITE")}</font></a></td>
<td><a href="#new"><font face="Arial Black" color="#000000">{t("WHAT'S NEW", "NOUVEAUTÉS")}</font></a></td>
<td><a href="#faq"><font face="Arial Black" color="#000000">FAQ</font></a></td>
<td><a href="#guestbook"><font face="Arial Black" color="#000000">{t("GUESTBOOK", "LIVRE D'OR")}</font></a></td>
<td><a href="#tinker"><font face="Arial Black" color="#000000">{t("MAKE IT YOURS", "LE MODIFIER")}</font></a></td>
</tr>
</table>
<br>
<table bgcolor="#000000" cellpadding="4"><tr><td><font face="Courier New" size="2" color="#00ff00">{t("You are visitor number", "Vous êtes le visiteur numéro")}</font>
<img src="{F}counter.gif" width="82" height="25" alt=""> <font face="Courier New" size="2" color="#00ff00">({t("approximately", "à peu près")})</font></td></tr></table>
<img src="{F}xmas.gif" width="251" height="62" alt="">
<br><br>
<img src="{F}chain.gif" width="288" height="17" alt=""><img src="{F}chain.gif" width="288" height="17" alt=""><br>
{hr}
<img src="img/press-key{t("", "-fr")}.gif" width="340" height="30" alt=""><br>
{hr}

<!-- ===================== DOWNLOAD ===================== -->
<a name="download" id="download"></a>
<br>
<table width="800" border="5" bordercolor="#c4ff00" cellpadding="10" bgcolor="#111111" background="img/found/bg-stone.gif">
<tr><td colspan="3" bgcolor="#c4ff00" align="center"><font face="Impact, Arial Black" size="7" color="#000000">{t("DOWNLOAD", "TÉLÉCHARGER")}</font> <img src="img/{t("free", "gratuit")}.gif" width="{t("130", "170")}" height="40" alt="{t("Free", "Gratuit")}"></td></tr>
<tr>
<td align="center" width="33%"><img src="{F}download-arrow.gif" width="145" height="106" alt=""><br>
<a href="{MAC}"><font face="Arial Black" size="5">&gt;&gt; {t("FOR MAC", "POUR MAC")} &lt;&lt;</font></a><br>
<font size="2">{t("macOS 14 or newer, Apple silicon and Intel", "macOS 14 ou plus récent, Apple silicon et Intel")}</font></td>
<td align="center" width="34%"><img src="{F}floppy.gif" width="90" height="90" alt=""><img src="{F}cd.gif" width="83" height="73" alt=""><br>
<img src="{F}data-download.gif" width="305" height="133" alt="" class="shrink"></td>
<td align="center" width="33%"><img src="{F}download-arrow.gif" width="145" height="106" alt=""><br>
<a href="{WIN}"><font face="Arial Black" size="5">&gt;&gt; {t("FOR WINDOWS", "POUR WINDOWS")} &lt;&lt;</font></a><br>
<font size="2">{t("Windows 10 or 11, 64-bit installer", "Windows 10 ou 11, installateur 64 bits")}</font></td>
</tr>
<tr><td colspan="3" bgcolor="#222200">
<img src="{F}warning.gif" width="50" height="40" alt="" align="left">
<font face="Verdana" size="3" color="#ffff00"><b>{t("The first time you open it, your computer asks if you're sure.", "À la première ouverture, votre ordinateur demande si vous êtes sûr.")}</b></font>
<font face="Verdana" size="3">{t("That's normal: Frames is made by people, not a company, so it doesn't carry a paid Apple or Microsoft certificate.", "C'est normal : Frames est fait par des gens, pas par une entreprise, et n'a donc pas de certificat payant d'Apple ou de Microsoft.")}</font>
<ul>
<li><font face="Verdana"><b>{t("Mac:", "Mac :")}</b> {t("unzip, drag Frames into Applications and open it. If macOS won't open it, go to <i>System Settings › Privacy &amp; Security</i>, scroll down and click <i>Open Anyway</i>.", "décompressez, glissez Frames dans Applications et ouvrez-le. Si macOS refuse, allez dans <i>Réglages Système › Confidentialité et sécurité</i>, descendez et cliquez sur <i>Ouvrir quand même</i>.")}</font></li>
<li><font face="Verdana"><b>{t("Windows:", "Windows :")}</b> {t("run the installer. If a blue box says \"Windows protected your PC\", click <i>More info</i>, then <i>Run anyway</i>.", "lancez l'installateur. Si un encadré bleu dit « Windows a protégé votre ordinateur », cliquez sur <i>Informations complémentaires</i>, puis <i>Exécuter quand même</i>.")}</font></li>
</ul>
<font face="Verdana" size="2" color="#aaaaaa">{t("Already have it? Frames tells you when a new version is ready (a small orange dot on the settings button) and asks before installing. Your projects stay put.", "Vous l'avez déjà ? Frames vous prévient quand une nouvelle version est prête (un petit point orange sur le bouton des réglages) et demande avant d'installer. Vos projets restent en place.")}</font>
</td></tr>
</table>
<br>
<img src="img/progress{t("", "-fr")}.gif" width="320" height="92" alt="">
<img src="{F}pc-typing.gif" width="150" height="150" alt="">
<img src="{F}freedom-fire.gif" width="381" height="127" alt="" class="shrink">
<img src="{F}download-50.gif" width="183" height="66" alt="">
<br>
<img src="{F}loading-green.gif" width="185" height="40" alt=""> <img src="{F}please-wait.gif" width="97" height="44" alt=""> <img src="{F}hourglass.gif" width="32" height="32" alt=""><img src="{F}hourglass2.gif" width="32" height="32" alt=""><img src="{F}hourglass.gif" width="32" height="32" alt="">
<br>
{rule}

<!-- ===================== TOUR ===================== -->
<a name="tour" id="tour"></a>
<font face="Impact, Arial Black" size="7" color="#c4ff00">{t("TAKE THE TOUR", "LA VISITE")}</font> <img src="{F}play-now.gif" width="156" height="117" alt=""><br>
<table border="4" bordercolor="#c4ff00" cellpadding="0" cellspacing="0"><tr><td><img src="img/tour.gif" width="480" height="308" alt="{t("A slideshow of Frames: the built-in browser, a moodboard, a storyboard, a colour palette and a typography board", "Un diaporama de Frames : le navigateur intégré, un moodboard, un storyboard, une palette de couleurs et une planche typographique")}"></td></tr></table>
<br>
<table width="800" border="4" bordercolor="#c4ff00" cellpadding="10" bgcolor="#111111" background="img/found/bg-stone.gif">
<tr><td>
<font face="Times New Roman" size="4">
<img src="{F}hand-cursor.gif" width="38" height="20" alt=""> <b><font color="#ffff00">{t("Hunt for references without leaving your board.", "Chassez les références sans quitter votre planche.")}</font></b> {t("Browse Are.na, Pinterest or any website inside Frames and drag what you like straight onto your board. No more messy downloads folder.", "Parcourez Are.na, Pinterest ou n'importe quel site dans Frames et glissez ce qui vous plaît direct sur votre planche. Fini le dossier Téléchargements en vrac.")}<br><br>
<img src="{F}hand-cursor.gif" width="38" height="20" alt=""> <b><font color="#ff66ff">Moodboards.</font></b> {t("Drop in pictures and videos, throw them anywhere, add text, notes, colour chips and scribbles.", "Déposez des images et des vidéos, balancez-les où vous voulez, ajoutez du texte, des notes, des pastilles de couleur et des gribouillis.")}<br><br>
<img src="{F}hand-cursor.gif" width="38" height="20" alt=""> <b><font color="#00ff00">Storyboards.</font></b> {t("Put your shots in order, group them in scenes, write what happens, then present it or save it as a video.", "Mettez vos plans dans l'ordre, regroupez-les en scènes, écrivez ce qui se passe, puis présentez-le ou enregistrez-le en vidéo.")}<br><br>
<img src="{F}hand-cursor.gif" width="38" height="20" alt=""> <b><font color="#ff9900">{t("Colour palettes.", "Palettes de couleurs.")}</font></b> {t("Keep colours in groups you name. Steal a colour from anywhere on your screen, or rip them out of a picture.", "Rangez vos couleurs dans des groupes que vous nommez. Volez une couleur n'importe où sur l'écran, ou arrachez-les d'une image.")}<br><br>
<img src="{F}hand-cursor.gif" width="38" height="20" alt=""> <b><font color="#00ffff">{t("Typography.", "Typographie.")}</font></b> {t("Try fonts side by side with your own words.", "Comparez des polices côte à côte avec vos propres mots.")}<br><br>
<img src="{F}hand-cursor.gif" width="38" height="20" alt=""> <b><font color="#ff3333">{t("Share it.", "Partagez.")}</font></b> {t("Moodboard as a picture, storyboard as a PDF or a video, or a whole project for a friend who has Frames too.", "Le moodboard en image, le storyboard en PDF ou en vidéo, ou un projet entier pour quelqu'un qui a aussi Frames.")}
</font>
</td></tr></table>
<br>
<table border="0" cellpadding="6"><tr>
<td><img src="img/moodboard.jpg" width="380" height="243" alt="{t("A moodboard with pictures, a line of text and four colour chips", "Un moodboard avec des images, une ligne de texte et quatre pastilles de couleur")}" border="3"></td>
<td><img src="img/storyboard.jpg" width="380" height="243" alt="{t("A storyboard with two scenes of three shots each", "Un storyboard avec deux scènes de trois plans")}" border="3"></td>
</tr><tr>
<td><img src="img/palette.jpg" width="380" height="243" alt="{t("A colour palette with three categories", "Une palette de couleurs en trois catégories")}" border="3"></td>
<td><img src="img/browse.jpg" width="380" height="243" alt="{t("The built-in browser open beside a moodboard", "Le navigateur intégré ouvert à côté d'un moodboard")}" border="3"></td>
</tr></table>
<font size="1" color="#888888">{t("Artworks in these pictures are public domain, from the", "Les œuvres sur ces images sont dans le domaine public, issues du")} <a href="https://www.clevelandart.org/open-access">Cleveland Museum of Art</a>.</font>
<br><br>
<img src="img/err{t("", "-fr")}-moodboard.gif" width="360" height="128" alt="">
<img src="{F}floppy2.gif" width="65" height="80" alt=""><img src="{F}cd2.gif" width="75" height="75" alt=""><img src="{F}pc-retro.gif" width="140" height="82" alt="">
<br>
{hr}

<!-- ===================== WHAT'S NEW ===================== -->
<a name="new" id="new"></a>
<table width="800" border="6" bordercolor="#c4ff00" cellpadding="10" bgcolor="#111111" background="img/found/bg-stone.gif">
<tr><td align="center" bgcolor="#c4ff00"><img src="{F}new-star.gif" width="76" height="53" alt=""> <font face="Impact, Arial Black" size="7" color="#000000">{t("WHAT'S NEW", "NOUVEAUTÉS")}</font> <img src="{F}new-red.gif" width="62" height="40" alt=""><img src="{F}new-blue.gif" width="47" height="47" alt=""><img src="img/hot.gif" width="70" height="34" alt=""></td></tr>
<tr><td><font face="Comic Sans MS, Chalkboard SE, cursive" size="4">
<img src="img/new.gif" width="64" height="28" alt=""> <b>{t("Mind maps", "Cartes mentales")}</b> <font color="#ff66ff">({t("Mac for now", "Mac pour l'instant")})</font> {t("Branch ideas out from the middle, hang pictures off them, fold parts away.", "Faites partir des idées du centre, accrochez-y des images, repliez des branches.")}<br>
<img src="img/new.gif" width="64" height="28" alt=""> <b>Notes</b> <font color="#ff66ff">({t("Mac for now", "Mac pour l'instant")})</font> {t("Write next to your boards, and link words to a picture, a section or another note.", "Écrivez à côté de vos planches, et reliez des mots à une image, une section ou une autre note.")}<br>
<img src="img/new.gif" width="64" height="28" alt=""> <b>{t("Split the window", "Divisez la fenêtre")}</b> <font color="#ff66ff">({t("Mac for now", "Mac pour l'instant")})</font> {t("into areas, choose what each one shows, save the layouts you like.", "en zones, choisissez ce que chacune affiche, gardez les dispositions qui vous plaisent.")}<br>
<img src="img/new.gif" width="64" height="28" alt=""> <b>{t("YouTube on your boards", "YouTube sur vos planches")}</b> <font color="#ff66ff">({t("Mac for now", "Mac pour l'instant")})</font> {t("Play videos in place or grab a still frame.", "Lisez une vidéo sur place ou capturez une image.")}<br>
<img src="img/new.gif" width="64" height="28" alt=""> <b>{t("Keep Frames on top", "Gardez Frames au premier plan")}</b> <font color="#ff66ff">({t("Mac for now", "Mac pour l'instant")})</font> {t("of other apps, see-through if you like.", "au-dessus des autres apps, transparent si vous voulez.")}<br>
<img src="img/new.gif" width="64" height="28" alt=""> <b>{t("Smaller library.", "Bibliothèque plus légère.")}</b> {t("Pictures take less space on your disk, with no visible change.", "Les images prennent moins de place sur le disque, sans différence visible.")}<br>
<img src="img/new.gif" width="64" height="28" alt=""> <b>{t("Updates itself,", "Se met à jour tout seul,")}</b> {t("and always asks first.", "et demande toujours avant.")}
</font></td></tr>
</table>
<br>
<img src="{F}system-error.gif" width="96" height="39" alt=""> <img src="img/err{t("", "-fr")}-inspiration.gif" width="360" height="128" alt=""> <img src="{F}bug.gif" width="30" height="30" alt=""><img src="{F}bug.gif" width="30" height="30" alt=""><img src="{F}bug.gif" width="30" height="30" alt="">
<br>
{rule}

<!-- ===================== FAQ (blue screen) ===================== -->
<a name="faq" id="faq"></a>
<table width="800" border="4" bordercolor="#c4ff00" cellpadding="20" bgcolor="#0000aa"><tr><td>
<font face="Courier New, Courier, monospace" color="#ffffff" size="3">
<center><font style="background:#aaaaaa" color="#0000aa"><b>&nbsp;FRAMES&nbsp;</b></font></center><br>
<b>{t("A question has occurred at 0028:C0011E36 in VXD VISUAL(01). The answers are below.", "Une question s'est produite en 0028:C0011E36 dans VXD VISUEL(01). Les réponses sont ci-dessous.")}</b><br><br>
<details><summary><b>* {t("Is it really free?", "C'est vraiment gratuit ?")}</b></summary>
{t("Yes. No subscription, no ads, no account. Frames is made by people who wanted this tool for themselves, and its licence says nobody can sell it, not even its author.", "Oui. Pas d'abonnement, pas de pub, pas de compte. Frames est fait par des gens qui voulaient cet outil pour eux, et sa licence dit que personne ne peut le vendre, pas même son auteur.")}<br><br></details>
<details><summary><b>* {t("Where are my projects kept? Does anything go online?", "Où sont gardés mes projets ? Est-ce que quelque chose part sur internet ?")}</b></summary>
{t("Everything stays on your computer. Frames only goes online when you browse a website or play an online video in it, and to check for a new version. This site has no cookies and no trackers either.", "Tout reste sur votre ordinateur. Frames ne va en ligne que quand vous parcourez un site ou lisez une vidéo en ligne dedans, et pour chercher une nouvelle version. Ce site n'a ni cookies ni traceurs non plus.")}<br>
Mac : ~/Library/Application Support/Frames<br>Windows : %APPDATA%\\Frames<br><br></details>
<details><summary><b>* {t("Can I open a Mac project on Windows (or the other way round)?", "Je peux ouvrir un projet Mac sur Windows (ou l'inverse) ?")}</b></summary>
{t("Yes. Both apps use the same files. Send a project from one and open it on the other.", "Oui. Les deux applications utilisent les mêmes fichiers. Envoyez un projet depuis l'une et ouvrez-le sur l'autre.")}<br><br></details>
<details><summary><b>* {t("What if I lose my work?", "Et si je perds mon travail ?")}</b></summary>
{t("Frames makes a backup every day by itself. To bring one back: File › Recover from Automatic Backups… It adds a copy and never replaces anything.", "Frames fait une sauvegarde par jour tout seul. Pour en récupérer une : Fichier › Récupérer depuis les sauvegardes automatiques… Cela ajoute une copie et ne remplace jamais rien.")}<br><br></details>
<details><summary><b>* {t("Which languages?", "Dans quelles langues ?")}</b></summary>
{t("English, French, Spanish, German and Italian. Light or dark, and you choose your own accent colour.", "Anglais, français, espagnol, allemand et italien. Clair ou sombre, et vous choisissez votre couleur d'accent.")}<br><br></details>
<details><summary><b>* {t("Handy keyboard shortcuts", "Raccourcis clavier pratiques")}</b></summary>
<table border="1" bordercolor="#aaaaff" cellpadding="3" cellspacing="0">
<tr><td><font color="#ffffff" face="Courier New">{t("To…", "Pour…")}</font></td><td><font color="#ffffff" face="Courier New">Mac</font></td><td><font color="#ffffff" face="Courier New">Windows</font></td></tr>
<tr><td><font color="#ffffff" face="Courier New">{t("New project", "Créer un projet")}</font></td><td><font color="#ffffff" face="Courier New">⌘N</font></td><td><font color="#ffffff" face="Courier New">Ctrl+N</font></td></tr>
<tr><td><font color="#ffffff" face="Courier New">{t("Add a section", "Ajouter une section")}</font></td><td><font color="#ffffff" face="Courier New">⌘T</font></td><td><font color="#ffffff" face="Courier New">Ctrl+T</font></td></tr>
<tr><td><font color="#ffffff" face="Courier New">{t("Search all projects", "Chercher partout")}</font></td><td><font color="#ffffff" face="Courier New">⌘F</font></td><td><font color="#ffffff" face="Courier New">Ctrl+F</font></td></tr>
<tr><td><font color="#ffffff" face="Courier New">{t("Present a storyboard", "Présenter un storyboard")}</font></td><td><font color="#ffffff" face="Courier New">⌘↩</font></td><td><font color="#ffffff" face="Courier New">Ctrl+{t("Enter", "Entrée")}</font></td></tr>
<tr><td><font color="#ffffff" face="Courier New">{t("Export", "Exporter")}</font></td><td><font color="#ffffff" face="Courier New">⌘E</font></td><td><font color="#ffffff" face="Courier New">Ctrl+E</font></td></tr>
<tr><td><font color="#ffffff" face="Courier New">{t("Undo", "Annuler")}</font></td><td><font color="#ffffff" face="Courier New">⌘Z</font></td><td><font color="#ffffff" face="Courier New">Ctrl+Z</font></td></tr>
</table><br></details>
<details><summary><b>* {t("Who can use Frames?", "Qui peut utiliser Frames ?")}</b></summary>
{t("Anyone working for themselves, non-profits, schools, and organisations owned equally by the people who work there. Not the police or the military. The", "Les personnes qui travaillent pour leur compte, les associations, les écoles, et les organisations détenues à parts égales par celles et ceux qui y travaillent. Pas la police ni l'armée. La")} <a href="{GH}/blob/main/LICENSE"><font color="#ffff55">{t("licence", "licence")}</font></a> {t("has the exact words.", "(en anglais) donne les termes exacts.")}<br><br></details>
<br><center>{t("Click a question to continue", "Cliquez sur une question pour continuer")} _</center>
</font>
</td></tr></table>
<br>
<img src="{F}pc-sad.gif" width="65" height="58" alt=""> <img src="{F}virus-download.gif" width="50" height="50" alt=""> <img src="{F}trash.gif" width="149" height="149" alt=""> <img src="{F}pc-face.gif" width="75" height="75" alt=""> <img src="{F}error-box.gif" width="50" height="50" alt="">
<br>
{hr}

<!-- ===================== GUESTBOOK ===================== -->
<a name="guestbook" id="guestbook"></a>
<img src="{F}sign-guestbook.gif" width="168" height="128" alt=""> <img src="{F}guestbook-cops.gif" width="192" height="123" alt="{t("View and sign my guestbook", "Voir et signer le livre d'or")}"> <img src="{F}guestbook-pencil.gif" width="90" height="108" alt=""> <img src="{F}smiley-flex.gif" width="108" height="61" alt=""><br>
<table width="800" border="5" bordercolor="#c4ff00" cellpadding="10" bgcolor="#111111" background="img/found/bg-stone.gif">
<tr><td colspan="3" align="center"><font face="Comic Sans MS, Chalkboard SE, cursive" size="5" color="#c4ff00"><b>{t("Something broken? An idea? Just want to say hi?", "Un truc qui cloche ? Une idée ? Envie de dire bonjour ?")}</b></font><br>
<font face="Verdana">{t("Every message gets read, and a lot of Frames came from messages like yours!!", "Chaque message est lu, et une bonne partie de Frames vient de messages comme le vôtre !!")}</font></td></tr>
<tr>
<td align="center" bgcolor="#c4ff00"><font size="6">🐛</font><br><a href="{GH}/issues/new?template=bug.yml"><font face="Arial Black" size="4" color="#000000">{t("SOMETHING'S WRONG", "ÇA NE MARCHE PAS")}</font></a><br><font size="2" color="#000000">{t("tell us what happened", "racontez ce qui s'est passé")}</font></td>
<td align="center" bgcolor="#c4ff00"><font size="6">💡</font><br><a href="{GH}/issues/new?template=idea.yml"><font face="Arial Black" size="4" color="#000000">{t("I HAVE AN IDEA", "J'AI UNE IDÉE")}</font></a><br><font size="2" color="#000000">{t("a feature, a change", "une fonction, un changement")}</font></td>
<td align="center" bgcolor="#c4ff00"><font size="6">👋</font><br><a href="{GH}/issues/new?template=hello.yml"><font face="Arial Black" size="4" color="#000000">{t("JUST SAYING HI", "JUSTE UN MOT")}</font></a><br><font size="2" color="#000000">{t("what you made, what you like", "ce que vous avez fait, ce que vous aimez")}</font></td>
</tr>
<tr><td colspan="3" align="center"><font size="2" color="#aaaaaa">{t("These open a short form on GitHub (a free account is needed).", "Ces liens ouvrent un petit formulaire sur GitHub (un compte gratuit est nécessaire). Vous pouvez écrire en français.")} <a href="{GH}/issues">{t("Read what others wrote", "Lire ce que les autres ont écrit")}</a>.</font></td></tr>
<tr><td colspan="3" align="center" bgcolor="#000000">
<a href="mailto:{EMAIL}?subject=Frames"><img src="{F}email-me-neon.gif" width="136" height="71" alt="{t("Email me", "Écrivez-moi")}" border="0"></a>
<a href="mailto:{EMAIL}?subject=Frames"><img src="{F}email-me-button.gif" width="90" height="90" alt="" border="0"></a>
<a href="mailto:{EMAIL}?subject=Frames"><img src="{F}email-me-pencil.gif" width="86" height="90" alt="" border="0"></a><br>
<font face="Verdana" size="3"><b>{t("No GitHub account? Send an email:", "Pas de compte GitHub ? Envoyez un mail :")}</b> <a href="mailto:{EMAIL}?subject=Frames"><font size="4">{EMAIL}</font></a></font><br>
<font face="Verdana" size="2" color="#aaaaaa">{t("Say which computer you use (Mac or Windows) and, if something went wrong, what you were doing. A screenshot helps a lot.", "Dites quel ordinateur vous utilisez (Mac ou Windows) et, si quelque chose s'est mal passé, ce que vous faisiez. Une capture d'écran aide beaucoup.")}</font>
</td></tr>
</table>
<br>
<img src="{F}guestbook-book.gif" width="80" height="88" alt=""> <img src="{F}cool.gif" width="92" height="49" alt=""> <img src="{F}cool-red.gif" width="128" height="97" alt="">
<br>
{rule}

<!-- ===================== MAKE IT YOURS ===================== -->
<a name="tinker" id="tinker"></a>
<img src="{F}under-construction.gif" width="126" height="54" alt=""> <img src="{F}pc-black.gif" width="98" height="104" alt=""> <img src="{F}under-construction.gif" width="126" height="54" alt=""><br>
<table width="800" border="4" bordercolor="#c4ff00" cellpadding="14" bgcolor="#000000"><tr><td>
<font face="Courier New, Courier, monospace" color="#c4ff00" size="3">
<font color="#888888">C:\\FRAMES&gt;</font> type {t("README.TXT", "LISEZMOI.TXT")}<br><br>
<font size="5"><b>{t("MAKE IT YOURS", "LE MODIFIER")}</b></font><br><br>
{t("Frames' code is public: you can read it, change it and share your version for free, within its", "Le code de Frames est public : vous pouvez le lire, le modifier et partager votre version gratuitement, dans le cadre de sa")} <a href="{GH}/blob/main/LICENSE">{t("licence", "licence")}</a>. {t("If you know a bit of Swift (Mac) or JavaScript (Windows), or want to learn:", "Si vous connaissez un peu Swift (Mac) ou JavaScript (Windows), ou si vous voulez apprendre :")}<br><br>
1. <b>{t("Copy it", "Copiez-le")}</b> {t("to your own GitHub account (a \"fork\").", "sur votre propre compte GitHub (un « fork »).")}<br>
2. <b>{t("Change", "Changez")}</b> {t("whatever you like, and try it on your computer.", "ce que vous voulez et essayez-le sur votre ordinateur.")}<br>
3. <b>{t("Send it back", "Renvoyez-le")}</b> {t("as a \"pull request\". If it fits, it goes into the main version for everyone.", "sous forme de « pull request ». Si ça colle, ça rejoint la version principale pour tout le monde.")}<br><br>
{t("Everything a developer needs is in the", "Tout ce qu'il faut pour développer est dans le")} <a href="{t(GH + "#for-developers", GH + "/blob/main/README.fr.md#pour-les-développeurs")}">{t("developer guide", "guide développeur")}</a>. {t("Not sure your idea fits? Ask first in the", "Pas sûr que votre idée colle ? Demandez d'abord dans le")} <a href="#guestbook">{t("guestbook", "livre d'or")}</a>.<br><br>
<font color="#888888">C:\\FRAMES&gt;</font> <span class="cursor">_</span>
</font>
</td></tr></table>
<br>
<img src="{F}binary-download.gif" width="580" height="60" alt="" class="shrink"><br>
<img src="{F}loading-bar.gif" width="269" height="50" alt=""> <img src="{F}download-blue.gif" width="154" height="40" alt=""> <img src="{F}download-button.gif" width="100" height="50" alt="">
<br><br>
{hr}

<!-- ===================== FOOTER ===================== -->
<img src="{F}frames-free.gif" width="100" height="100" alt="{t("This site is frames free", "Ce site est garanti sans frames")}"><br>
<img src="img/btn-frames.gif" width="88" height="31" alt="{t("Frames app", "Application Frames")}">
<img src="img/btn-mac-win.gif" width="88" height="31" alt="{t("Mac and Windows", "Mac et Windows")}">
<img src="img/btn-dark.gif" width="88" height="31" alt="{t("Dark mode", "Mode sombre")}">
<img src="img/btn-no-cookies.gif" width="88" height="31" alt="{t("No cookies", "Pas de cookies")}">
<img src="img/btn-no-trackers.gif" width="88" height="31" alt="{t("No trackers", "Pas de traceurs")}">
<img src="img/btn-html.gif" width="88" height="31" alt="{t("Plain HTML", "HTML tout simple")}">
<img src="img/btn-any-browser.gif" width="88" height="31" alt="{t("Best viewed with any browser", "Pour tous les navigateurs")}">
<br><br>
<font face="Verdana" size="2">{t("Made by", "Fait par")} <a href="https://github.com/fuckofflee">Lee</a> {t("and", "et")} <a href="{GH}/graphs/contributors">{t("friends", "des amis")}</a> · <a href="{GH}">{t("Source code", "Code source")}</a> · <a href="{GH}/releases">{t("All versions", "Toutes les versions")}</a></font><br>
<font face="Verdana" size="1" color="#888888">{t("Old-web GIFs found with", "GIF du vieux web trouvés avec")} <a href="https://gifcities.org">GifCities</a>{t(", the Internet Archive's GeoCities GIF search.", ", la recherche de GIF GeoCities de l'Internet Archive.")}<br>
{t("Best viewed with any browser at 800×600. Made with Notepad (not really).", "À voir avec n'importe quel navigateur en 800×600. Fait avec le Bloc-notes (pas vraiment).")}</font>
<br><br>
<img src="{F}counter2.gif" width="120" height="20" alt="">
<br><br>
</center>
</td></tr></table>

<marquee bgcolor="#000000" direction="right" scrollamount="6"><font face="Courier New" color="#c4ff00"><b>{t("*** THANKS FOR VISITING!!! *** COME BACK SOON *** DON'T FORGET TO SIGN THE GUESTBOOK ***", "*** MERCI DE VOTRE VISITE !!! *** REVENEZ VITE *** N'OUBLIEZ PAS DE SIGNER LE LIVRE D'OR ***")}</b></font></marquee>

</body>
</html>
'''


for lang, name in [('en', 'index.html'), ('fr', 'fr.html')]:
    open(R + '/site/' + name, 'w', encoding='utf-8').write(page(lang))
print('ok')
