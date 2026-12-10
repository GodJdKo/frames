# The Frames website

A one-page site in the spirit of the old web, dark and a bit broken on purpose ("software gore"): each section is a fake window (installer, media player, Notepad, a blue screen for the questions, a DOS prompt for developers), with error boxes, stuck progress bars, glitches and old-web GIFs lying around. Plain HTML and CSS, no JavaScript, no web fonts, no cookies, no trackers. English at `index.html`, French at `fr.html`.

## What's in here

```
site/
├── index.html          English page
├── fr.html             French page (same layout, same anchors)
├── style.css           all the styling, shared by both pages
├── favicon.png         32×32 tab icon
├── .nojekyll           tells GitHub Pages to serve the files as they are
├── README.md           this file
├── tools/              scripts that draw our own pictures (not needed to host the site)
│   ├── make_gore.py    glitch logo, error windows, progress bars, static, glitch bar, words, badges
│   └── make_gifs.py    spinning app icon, glitchy screenshot slideshow
└── img/
    ├── logo-glitch.gif, logo-spin.gif, apple-touch-icon.png
    ├── tour.gif, *.jpg              screenshots (from docs/images)
    ├── err-*.gif, progress*.gif, press-key*.gif   fake dialogs (English and French)
    ├── tex-static.gif, tex-stars.gif, glitch-bar.gif
    ├── free, gratuit, new, hot .gif, btn-*.gif
    └── found/                       old-web GIFs found on GifCities (computers, floppies, hourglasses…)
```

`img/found/` holds GIFs found through [GifCities](https://gifcities.org), the Internet Archive's search of GeoCities GIFs. Their authors are unknown and they were shared freely on 1990s homepages, which is how old-web sites always used them; if you'd rather not host them, delete the folder and the `<img>` tags that point to it, the page still works.

Every page section has an anchor, so you can link straight to it: `#download`, `#tour`, `#new`, `#faq`, `#guestbook`, `#tinker`.

## Putting it online with GitHub Pages

The workflow `.github/workflows/pages.yml` publishes this folder each time something in `site/` changes on `main`.

1. In the repository on GitHub: **Settings › Pages › Build and deployment › Source: GitHub Actions**.
2. Merge, or run the **Website** workflow once from the Actions tab.
3. The site appears at `https://fuckofflee.github.io/frames/`.

If you'd rather not use a workflow, any static host works: upload the contents of `site/` as they are. All links inside the site are relative.

A custom domain: add it under Settings › Pages, and the workflow keeps working.

## Before publishing

- **Contact email.** Both pages point to `enzo.cetera@ensaama.net`. To change it, search for it in `index.html` and `fr.html`.
- **"What's new"** lists the features of version 1.5. Remove any that aren't in the release the download buttons point to.

## Feedback forms

The three guestbook buttons open the issue forms in `.github/ISSUE_TEMPLATE/` (`bug.yml`, `idea.yml`, `hello.yml`). They add the labels `bug`, `idea` and `feedback` if those labels exist in the repository.

## Changing things

- Text: edit the two HTML files. Keep them in step.
- Pictures: everything outside `img/found/` is drawn by the two scripts in `tools/`. From the repository root: `python3 site/tools/make_gore.py .` and `python3 site/tools/make_gifs.py .` (Pillow and the DejaVu fonts needed). After changing `docs/images/*.png`, also re-export the JPEGs at 640×410.
- No build step. Open `index.html` in a browser to preview.
