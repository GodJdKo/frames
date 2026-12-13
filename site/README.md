# The Frames website

A one-page homepage the way people made them in 1999: tables, `<center>`, `<font>`, `<marquee>`, a visitor counter, a guestbook, and as many GIFs as fit, on a dark metal-plate background with stone panels and the app's lime accent, with a few "software gore" touches (error boxes, stuck progress bars, a blue screen for the questions, a DOS prompt for developers). No JavaScript, no web fonts, no cookies, no trackers. English at `index.html`, French at `fr.html`.

## What's in here

```
site/
├── index.html          English page   } both written by tools/build_pages.py:
├── fr.html             French page    } edit the text there, not in the HTML
├── style.css           tiny: small-screen fixes and CRT lines
├── favicon.png
├── .nojekyll           tells GitHub Pages to serve the files as they are
├── README.md           this file
├── tools/              not needed to host the site
│   ├── build_pages.py  the one template both pages come from
│   ├── make_gore.py    glitch logo, fake error windows, progress bars, static, glitch bar, words, badges
│   ├── make_gifs.py    spinning app icon, glitchy screenshot slideshow
│   └── make_metal.py   brushed-metal page background (img/bg-metal.gif)
└── img/
    ├── logo-glitch.gif, logo-spin.gif, apple-touch-icon.png
    ├── tour.gif, *.jpg              screenshots (from docs/images)
    ├── err-*.gif, progress*.gif, press-key*.gif   fake dialogs (English and French)
    ├── glitch-bar.gif, free/gratuit/new/hot.gif, btn-*.gif
    └── found/                       old-web GIFs found on GifCities, plus bg-stone.gif
                                     (GifCities textures, darkened)
```

`img/found/` holds GIFs found through [GifCities](https://gifcities.org), the Internet Archive's search of GeoCities GIFs: computers, floppies, hourglasses, loading bars, "sign my guestbook", "email me", "NEW!" and so on. Their authors are unknown and they were shared freely on 1990s homepages, which is how old-web sites always used them. If you'd rather not host them, delete the folder and the lines that use it in `tools/build_pages.py`.

Every section has an anchor, so you can link straight to it: `#download`, `#tour`, `#new`, `#faq`, `#guestbook`, `#tinker`.

## Putting it online with GitHub Pages

The workflow `.github/workflows/pages.yml` publishes this folder each time something in `site/` changes on `main`.

1. In the repository on GitHub: **Settings › Pages › Build and deployment › Source: GitHub Actions**.
2. Merge, or run the **Website** workflow once from the Actions tab.
3. The site appears at `https://fuckofflee.github.io/frames/`.

If you'd rather not use a workflow, any static host works: upload the contents of `site/` as they are. All links inside the site are relative.

A custom domain: add it under Settings › Pages, and the workflow keeps working.

## Before publishing

- **Contact email.** Both pages point to `leon.martin-bergot@ensaama.net`. To change it, search for it in `index.html` and `fr.html`.
- **"What's new"** lists the features of version 1.5. Remove any that aren't in the release the download buttons point to.

## Feedback forms

The three guestbook buttons open the issue forms in `.github/ISSUE_TEMPLATE/` (`bug.yml`, `idea.yml`, `hello.yml`). They add the labels `bug`, `idea` and `feedback` if those labels exist in the repository.

## Changing things

- Text: edit `tools/build_pages.py` (each sentence is there in English and French), then run `python3 site/tools/build_pages.py .` from the repository root.
- Pictures: everything outside `img/found/` is drawn by the scripts in `tools/`. From the repository root: `python3 site/tools/make_gore.py .`, `python3 site/tools/make_gifs.py .` and `python3 site/tools/make_metal.py` (Pillow and the DejaVu fonts needed). After changing `docs/images/*.png`, also re-export the JPEGs at 640×410.
- No build step. Open `index.html` in a browser to preview.
