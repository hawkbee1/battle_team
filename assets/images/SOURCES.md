# Pictures: sources

`loading_screen.jpg`, the loading screen's picture, is the splash picture the designer of Battle Team gave on 2026-12-21, kept whole in `assets_src/images/loading_screen.png` (1672 × 941). It is cut above the loading bar drawn in it, at 792 px, since the screen draws its own bar, label and motto, and saved as a JPEG:

```sh
convert assets_src/images/loading_screen.png -crop 1672x792+0+0 +repage \
  -strip -sampling-factor 4:2:0 -quality 85 assets/images/loading_screen.jpg
```

Its size and the place of its title are in `lib/loading/widgets/loading_picture.dart` and `web/loading_screen.js`: a new cut changes them both.
