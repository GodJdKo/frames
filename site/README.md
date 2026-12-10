# The Frames website

A one-page site in the spirit of the old web, dark and loud: plain HTML and CSS, animated GIFs (skulls, dripping slime, flames, blood, critters), no JavaScript, no web fonts, no cookies, no trackers. English at `index.html`, French at `fr.html`.

## What's in here

```
site/
├── index.html          English page
├── fr.html             French page (same layout, same anchors)
├── style.css           all the styling, shared by both pages
├── favicon.png         32×32 tab icon
├── .nojekyll           tells GitHub Pages to serve the files as they are
├── README.md           this file
├── tools/              scripts that draw the pictures (not needed to host the site)
│   ├── make_dark.py    skulls, logo, flames, drips, critters, textures, badges
│   └── make_gifs.py    spinning app icon, mail icon, screenshot slideshow
└── img/
    ├── logo-drip.gif, logo-spin.gif, apple-touch-icon.png   logos
    ├── tour.gif                     slideshow of the screenshots
    ├── moodboard/storyboard/palette/browse.jpg   screenshots (from docs/images)
    ├── skull, eyeball, bat, spider, fly .gif      critters
    ├── flames, drip-divider, lights .gif          bars and borders
    ├── free, gratuit, new, hot, enter, mail .gif  flashing words and icons
    ├── tex-*.png, tex-stars.gif     background textures of each band
    └── btn-*.gif                    88×31 badges in the footer
```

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
- Pictures: every GIF and texture is drawn by the two scripts in `tools/`. From the repository root: `python3 site/tools/make_dark.py .` and `python3 site/tools/make_gifs.py .` (Pillow and the DejaVu fonts needed). After changing `docs/images/*.png`, also re-export the JPEGs at 640×410.
- No build step. Open `index.html` in a browser to preview.
