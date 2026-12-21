// The web page's copy of the app's loading screen (lib/loading/), shown while
// the Flutter engine downloads and starts: the same picture, placed the same
// way, the same bar and motto, so that the app's own loading screen takes
// over without a change (flutter_bootstrap.js removes this one on the app's
// first frame). The placing follows loadingPictureRect and LoadingPicture
// number for number: change them together.
(function () {
  'use strict';

  // The app's language: the first of the browser's it has, else English, as
  // Flutter picks it.
  const language =
    (navigator.languages || [navigator.language || 'en'])
      .map((tag) => tag.toLowerCase().split('-')[0])
      .find((code) => code === 'en' || code === 'fr') || 'en';
  const texts = {
    en: { label: 'Loading…', motto: 'Join a team. Fight together. Win!' },
    fr: {
      label: 'Chargement…',
      motto: 'Rejoignez une équipe. Combattez ensemble. Gagnez\u00a0!',
    },
  }[language];
  document.documentElement.lang = language;
  document.getElementById('loading-label').textContent = texts.label;
  document.getElementById('loading-motto').textContent = texts.motto;

  // The picture is 1672 × 792; its title needs 680 px of its width.
  const pictureWidth = 1672;
  const pictureHeight = 792;
  const titleSpan = 680;

  const screen = document.getElementById('loading-screen');
  const picture = document.getElementById('loading-picture');
  const fill = document.getElementById('loading-fill');

  // As large as covers the screen, unless the title would be cut, and then
  // as large as keeps it whole; in the middle across, a third of the way
  // down. On a tall screen, its sky above it and its ground below it,
  // darker down to the bar.
  function place() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    const cover = Math.max(w / pictureWidth, h / pictureHeight);
    const scale = Math.min(cover, w / titleSpan);
    const width = pictureWidth * scale;
    const height = pictureHeight * scale;
    picture.style.width = `${width}px`;
    picture.style.height = `${height}px`;
    picture.style.left = `${(w - width) / 2}px`;
    const top = (h - height) * 0.3;
    picture.style.top = `${top}px`;
    screen.classList.toggle('loading-tall', height < h);
    fill.style.background = `linear-gradient(to bottom, #3A8BEA 0, #3A8BEA ${top}px, #A58D59 ${top + height}px, #2E2A1F 100%)`;
  }

  place();
  window.addEventListener('resize', place);
})();
