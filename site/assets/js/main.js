(() => {
  'use strict';

  const root = document.documentElement;
  const $ = (selector, scope = document) => scope.querySelector(selector);
  const $$ = (selector, scope = document) => Array.from(scope.querySelectorAll(selector));

  root.classList.add('js-reveal');

  /* ------------------------------------------------------------------------
     Theme
     ------------------------------------------------------------------------ */

  const THEME_KEY = 'sangmorse-theme';
  const themeMeta = $('meta[name="theme-color"]');

  function applyTheme(theme, persist = true) {
    root.setAttribute('data-theme', theme);
    if (themeMeta) themeMeta.setAttribute('content', theme === 'dark' ? '#101312' : '#F6F6F3');
    if (persist) {
      try {
        localStorage.setItem(THEME_KEY, theme);
      } catch (e) {
        /* storage can be blocked */
      }
    }
  }

  const themeToggle = $('#theme-toggle');
  if (themeToggle) {
    themeToggle.addEventListener('click', () => {
      applyTheme(root.getAttribute('data-theme') === 'dark' ? 'light' : 'dark');
    });
  }

  if (window.matchMedia) {
    const media = window.matchMedia('(prefers-color-scheme: dark)');
    const onSystemTheme = (event) => {
      let saved = null;
      try {
        saved = localStorage.getItem(THEME_KEY);
      } catch (e) {}
      if (!saved) {
        root.setAttribute('data-theme', event.matches ? 'dark' : 'light');
        if (themeMeta) themeMeta.setAttribute('content', event.matches ? '#101312' : '#F6F6F3');
      }
    };
    if (media.addEventListener) media.addEventListener('change', onSystemTheme);
  }

  applyTheme(root.getAttribute('data-theme') === 'dark' ? 'dark' : 'light', false);

  /* ------------------------------------------------------------------------
     Language (Vietnamese is in the markup, English lives here)
     ------------------------------------------------------------------------ */

  const LANG_KEY = 'sangmorse-lang';
  const en = {
    title: 'Sangmorse — Morse reception trainer, shortwave receiver and signed LAN exams',
    description:
      'Sangmorse is a bilingual Morse reception trainer, realistic shortwave receiver and signed LAN exam platform for Android, Windows, macOS and iOS.',

    'a11y.skip': 'Skip to content',

    'nav.aria': 'Main navigation',
    'nav.features': 'Features',
    'nav.gallery': 'Screenshots',
    'nav.exam': 'LAN exams',
    'nav.download': 'Download',
    'nav.downloadBtn': 'Download',
    'nav.lang': 'VI — Switch to Vietnamese',
    'nav.theme': 'Toggle light/dark theme',
    'nav.menu': 'Open menu',
    'nav.menuClose': 'Close menu',

    'hero.badge': 'Version 0.2.4 · Android · Windows · macOS · iOS',
    'hero.title1': 'Hear it.',
    'hero.title2': 'Copy it.',
    'hero.title3': 'Master it.',
    'hero.lead':
      'Sangmorse trains the skill that matters in radio work: copying what you hear. Reproducible seeded transmissions, a realistic shortwave receiver, per-character scoring and a LAN exam with Ed25519-signed results.',
    'hero.ctaDownload': 'Get the release',
    'hero.ctaFeatures': 'Explore features',
    'hero.meta': 'Free · Open source · No account, no telemetry',
    'hero.console': 'sangmorse — reception practice',
    'hero.imgAlt': 'Sangmorse practice screen showing the PARIS PARIS transmission',
    'hero.chip1': 'Clean signal',
    'hero.chip2': 'Ed25519-signed results',

    'stats.timing': 'International Morse standard',
    'stats.audio': 'Sine synthesis, WAV export',
    'stats.signed': 'Cryptographically signed exam results',
    'stats.offlineValue': '100% offline',
    'stats.offline': 'Data stays on your device',

    'features.eyebrow': 'Features',
    'features.title': 'Everything you need to hear clearly and copy accurately',
    'features.lead':
      'From the signal synthesiser to signed exams — every part is built for real-world reception practice.',

    'f1.title': 'Precise timing',
    'f1.desc':
      'ITU-R M.1677 alphabet, PARIS standard, Farnsworth spacing, 48 kHz sine with a raised-cosine envelope and 16-bit WAV export.',
    'f2.title': 'Realistic shortwave receiver',
    'f2.desc':
      'Background noise, QSB fading, crackle, IF bandwidth, distortion and hum — all deterministic by seed.',
    'f3.title': 'Deliberate practice',
    'f3.desc':
      'Vietnamese bản điện framing (= … +), five-word groups, abbreviated numeral table, Koch progression, speed ramp, SM-2 spaced repetition and a confusion matrix.',
    'f4.title': 'Per-character scoring',
    'f4.desc':
      'Character-by-character diff instead of a single pass/fail score, plus live highlighting of the character being keyed.',
    'f5.title': 'Timed self-tests',
    'f5.desc':
      '5–200 group tests, replay limits, automatic submit, comparison against the previous attempt and optional answer reveal after submitting.',
    'f6.title': 'LAN exams',
    'f6.desc':
      'Teacher dashboard, join codes and QR, roster CSV, live commands, kiosk mode, review mode and PDF reports.',
    'f7.title': 'Custom symbols',
    'f7.desc':
      'Add new characters or override built-in signals from Settings or the Morse table, with a warning before saving a duplicate pattern.',
    'f8.title': 'Bilingual & private',
    'f8.desc':
      'Switch Vietnamese/English at runtime and keep your choice. Progress stays on the device — no account, no cloud, no telemetry.',

    'gallery.eyebrow': 'Screenshots',
    'gallery.title': 'A calm interface that reads well in a classroom',
    'gallery.lead':
      'Light and dark themes, responsive layout and a palette inspired by radio console panels. Click any image to enlarge.',

    'shot.home.title': 'Practice',
    'shot.home.desc': 'Resizable transmission box, live character tracking and instant scoring.',
    'shot.home.alt': 'Practice screen with the resizable transmission box',
    'shot.morse.title': 'Morse alphabet',
    'shot.morse.desc': 'ITU alphabet with a custom signal marked by an amber border.',
    'shot.morse.alt': 'Morse alphabet with a customised signal',
    'shot.selftest.title': 'Timed self-test',
    'shot.selftest.desc': 'Configure group count, speed, replay limits and numeral style.',
    'shot.selftest.alt': 'Timed self-test configuration',
    'shot.progress.title': 'Progress',
    'shot.progress.desc': 'Progress dashboard, recent history and practice roadmap.',
    'shot.progress.alt': 'Progress dashboard and recent history',
    'shot.calibration.title': 'Audio calibration',
    'shot.calibration.desc': 'Dial in volume, speed and pitch before practising.',
    'shot.calibration.alt': 'Audio calibration screen',
    'shot.exam.title': 'Signed exam',
    'shot.exam.desc': 'Join with a code or QR; results are signed with Ed25519.',
    'shot.exam.alt': 'LAN exam join screen',
    'shot.settings.title': 'Settings',
    'shot.settings.desc': 'Customise keying, theme, language and symbols.',
    'shot.settings.alt': 'Settings screen',
    'shot.about.title': 'About',
    'shot.about.desc': 'Links to the repository, releases and licence.',
    'shot.about.alt': 'About section with repository and release links',

    'exam.eyebrow': 'Verifiable LAN exams',
    'exam.title': 'Answers stay on the server. Results leave signed.',
    'exam.lead':
      'The server keeps the message text, master seed and signing key. Candidates receive only rendered WAV audio and, after submitting, a signed score — no answer ever leaves the classroom host.',
    'exam.s1.title': 'Create an exam',
    'exam.s1.desc': 'Import a roster CSV, then generate join codes and QR links for candidates.',
    'exam.s2.title': 'Candidates join',
    'exam.s2.desc': 'They receive only rendered audio and never see the message text.',
    'exam.s3.title': 'Monitor live',
    'exam.s3.desc':
      'Watch joins, submissions and focus loss; send start, pause, extend, announce and finish commands.',
    'exam.s4.title': 'Sign and save',
    'exam.s4.desc': 'Ed25519 results, an append-only audit chain, and signed CSV/PDF exports.',
    'exam.link': 'Read the architecture & protocol',
    'exam.term1': 'create exam → joinCode + QR',
    'exam.term2': 'WAV audio — no answer text',
    'exam.term3': 'submit → Ed25519-signed result',
    'exam.term4': 'audit chain + CSV/PDF',
    'exam.note':
      'Designed for a trusted classroom network — add TLS and real authentication before exposing it to the internet.',

    'download.eyebrow': 'Download',
    'download.title': 'Choose your platform',
    'download.lead':
      'The latest release for Windows, Android, macOS and the iOS simulator. Checksums and release notes are on the releases page.',
    'dl.windows.name': 'Windows 10/11 x64',
    'dl.windows.note': 'Unzip and run Sangmorse\\sangmorse_app.exe',
    'dl.android.name': 'Android 6.0+',
    'dl.android.note': 'Allow installation from unknown sources to install the APK.',
    'dl.macos.name': 'macOS 10.15+',
    'dl.macos.note': 'Open Sangmorse.app; right-click → Open on first launch.',
    'dl.ios.name': 'iOS simulator',
    'dl.ios.note': 'Runner.app for Xcode Simulator or Appetize.io.',
    'dl.button': 'Download',
    'dl.github': 'All releases & checksums',
    'dl.note':
      'The Android APK is signed with the project debug key for internal testing and is not published to Google Play. The iOS artifact targets the simulator; a physical device build requires an Apple Developer certificate.',

    'stack.eyebrow': 'Architecture',
    'stack.title': 'Four pure Dart packages, two applications',
    'stack.lead':
      'Timing, audio and protocol cores are isolated from the UI so they can be tested on the Dart VM and reused by CLIs and the exam server.',
    'stack.morse.desc': 'ITU alphabet, timing, message generation, scoring, Koch, SRS, bản điện.',
    'stack.audio.desc': 'Sine synthesis, envelopes, WAV export, shortwave receiver model.',
    'stack.proto.desc': 'Exam specs, join codes, seeds, signed results, roster CSV, commands.',
    'stack.ui.desc': 'Design tokens, light/dark themes, logo, shared widgets.',
    'stack.app.desc': 'Flutter app for Android, Windows, iOS and macOS.',
    'stack.server.desc': 'shelf HTTP + WebSocket + SQLite for LAN exams.',
    'stack.link': 'View ARCHITECTURE.md',

    'cta.title': 'Ready to hear more clearly?',
    'cta.lead': 'Download Sangmorse, practise ten minutes a day and watch every character improve.',
    'cta.download': 'Get the release',
    'cta.github': 'View source code',

    'footer.tagline': 'Hear it. Copy it. Master it.',
    'footer.about':
      'Bilingual Morse reception trainer, realistic shortwave receiver and signed LAN exam platform. Built with Flutter and Dart.',
    'footer.colProject': 'Project',
    'footer.readme': 'Overview',
    'footer.architecture': 'Architecture',
    'footer.roadmap': 'Roadmap',
    'footer.contributing': 'Contributing',
    'footer.colLegal': 'Legal',
    'footer.license': 'Apache License 2.0',
    'footer.privacy': 'Privacy',
    'footer.security': 'Security',
    'footer.trademark': 'Trademark',
    'footer.colLinks': 'Links',
    'footer.releases': 'Releases',
    'footer.issues': 'Issues & requests',
    'footer.support': 'Support',
    'footer.rights': '© 2026 Sangmorse contributors. Released under the Apache License 2.0.',
    'footer.built': 'Built with Flutter & Dart',

    'lightbox.label': 'Screenshot viewer',
    'lightbox.close': 'Close',
    'lightbox.prev': 'Previous image',
    'lightbox.next': 'Next image',
  };

  const textNodes = $$('[data-i18n]').map((el) => ({
    el,
    key: el.getAttribute('data-i18n'),
    vi: el.textContent,
  }));

  const attrBindings = [];
  $$('[data-i18n-alt]').forEach((el) => {
    attrBindings.push({
      el,
      attr: 'alt',
      key: el.getAttribute('data-i18n-alt'),
      vi: el.getAttribute('alt') || '',
    });
  });
  $$('[data-i18n-aria-label]').forEach((el) => {
    attrBindings.push({
      el,
      attr: 'aria-label',
      key: el.getAttribute('data-i18n-aria-label'),
      vi: el.getAttribute('aria-label') || '',
    });
  });

  const metaDescription = $('meta[name="description"]');
  const viTitle = document.title;
  const viDescription = metaDescription ? metaDescription.getAttribute('content') : '';

  const langToggle = $('#lang-toggle');
  const menuToggle = $('#menu-toggle');
  const navLinks = $('#nav-links');
  const lightbox = $('#lightbox');
  const lightboxImg = $('#lightbox-img');
  const lightboxCaption = $('#lightbox-caption');
  const shots = $$('.shot');
  let currentShot = -1;
  let currentLang = 'vi';

  function updateMenuLabel() {
    if (!menuToggle) return;
    const expanded = menuToggle.getAttribute('aria-expanded') === 'true';
    const key = expanded ? 'nav.menuClose' : 'nav.menu';
    menuToggle.setAttribute('aria-label', currentLang === 'en' ? en[key] : key === 'nav.menu' ? 'Mở menu' : 'Đóng menu');
  }

  function setLang(lang) {
    currentLang = lang === 'en' ? 'en' : 'vi';
    const isEn = currentLang === 'en';

    textNodes.forEach(({ el, key, vi }) => {
      el.textContent = isEn ? en[key] ?? vi : vi;
    });

    attrBindings.forEach(({ el, attr, key, vi }) => {
      el.setAttribute(attr, isEn ? en[key] ?? vi : vi);
    });

    document.title = isEn ? en.title : viTitle;
    if (metaDescription) metaDescription.setAttribute('content', isEn ? en.description : viDescription);
    root.setAttribute('lang', isEn ? 'en' : 'vi');

    if (langToggle) langToggle.textContent = isEn ? 'VI' : 'EN';

    updateMenuLabel();
    refreshLightboxCaption();

    try {
      localStorage.setItem(LANG_KEY, currentLang);
    } catch (e) {}
  }

  if (langToggle) {
    langToggle.addEventListener('click', () => {
      setLang(currentLang === 'en' ? 'vi' : 'en');
    });
  }

  let initialLang = null;
  try {
    initialLang = localStorage.getItem(LANG_KEY);
  } catch (e) {}
  if (!initialLang) {
    const param = new URLSearchParams(window.location.search).get('lang');
    if (param === 'en' || param === 'vi') initialLang = param;
  }
  if (!initialLang) {
    const navLang = (navigator.language || 'vi').toLowerCase();
    initialLang = navLang.startsWith('vi') ? 'vi' : 'en';
  }
  setLang(initialLang);

  /* ------------------------------------------------------------------------
     Header, mobile menu
     ------------------------------------------------------------------------ */

  const header = $('#site-header');
  const onScroll = () => {
    if (header) header.classList.toggle('scrolled', window.scrollY > 6);
  };
  onScroll();
  window.addEventListener('scroll', onScroll, { passive: true });

  function closeMenu() {
    if (!menuToggle || !navLinks) return;
    menuToggle.setAttribute('aria-expanded', 'false');
    navLinks.classList.remove('open');
    updateMenuLabel();
  }

  if (menuToggle && navLinks) {
    menuToggle.addEventListener('click', () => {
      const open = menuToggle.getAttribute('aria-expanded') === 'true';
      menuToggle.setAttribute('aria-expanded', String(!open));
      navLinks.classList.toggle('open', !open);
      updateMenuLabel();
    });

    navLinks.addEventListener('click', (event) => {
      if (event.target.closest('a')) closeMenu();
    });

    document.addEventListener('click', (event) => {
      if (
        navLinks.classList.contains('open') &&
        !navLinks.contains(event.target) &&
        !menuToggle.contains(event.target)
      ) {
        closeMenu();
      }
    });

    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape') closeMenu();
    });

    window.addEventListener('resize', () => {
      if (window.innerWidth > 860) closeMenu();
    });
  }

  /* ------------------------------------------------------------------------
     Reveal on scroll
     ------------------------------------------------------------------------ */

  const revealEls = $$('.reveal');
  if ('IntersectionObserver' in window) {
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('visible');
            io.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.12, rootMargin: '0px 0px -36px 0px' }
    );
    revealEls.forEach((el) => io.observe(el));
  } else {
    revealEls.forEach((el) => el.classList.add('visible'));
  }

  /* ------------------------------------------------------------------------
     Screenshot lightbox
     ------------------------------------------------------------------------ */

  function captionFor(index) {
    const figcaption = $('figcaption', shots[index]);
    if (!figcaption) return '';
    const title = $('strong', figcaption);
    const desc = $('span', figcaption);
    return [title ? title.textContent : '', desc ? desc.textContent : ''].filter(Boolean).join(' — ');
  }

  function refreshLightboxCaption() {
    if (currentShot < 0 || !lightboxCaption) return;
    lightboxCaption.textContent = captionFor(currentShot);
    const sourceImg = $('img', shots[currentShot]);
    if (sourceImg && lightboxImg) lightboxImg.alt = sourceImg.alt;
  }

  function showShot(index) {
    if (!shots.length || !lightboxImg) return;
    currentShot = (index + shots.length) % shots.length;
    const sourceImg = $('img', shots[currentShot]);
    if (!sourceImg) return;
    lightboxImg.src = sourceImg.currentSrc || sourceImg.src;
    lightboxImg.alt = sourceImg.alt;
    if (lightboxCaption) lightboxCaption.textContent = captionFor(currentShot);
  }

  function openLightbox(index) {
    if (!lightbox) return;
    showShot(index);
    if (typeof lightbox.showModal === 'function') {
      if (!lightbox.open) lightbox.showModal();
    } else {
      lightbox.setAttribute('open', '');
    }
  }

  function closeLightbox() {
    if (!lightbox) return;
    if (typeof lightbox.close === 'function') {
      lightbox.close();
    } else {
      lightbox.removeAttribute('open');
    }
  }

  shots.forEach((shot, index) => {
    const button = $('[data-lightbox]', shot);
    if (button) {
      button.addEventListener('click', () => openLightbox(index));
    }
  });

  if (lightbox) {
    const closeBtn = $('#lightbox-close');
    const prevBtn = $('#lightbox-prev');
    const nextBtn = $('#lightbox-next');
    const inner = $('.lightbox-inner', lightbox);

    if (closeBtn) closeBtn.addEventListener('click', closeLightbox);
    if (prevBtn) prevBtn.addEventListener('click', () => showShot(currentShot - 1));
    if (nextBtn) nextBtn.addEventListener('click', () => showShot(currentShot + 1));

    lightbox.addEventListener('click', (event) => {
      if (event.target === lightbox || event.target === inner) closeLightbox();
    });

    lightbox.addEventListener('close', () => {
      currentShot = -1;
      if (lightboxImg) lightboxImg.removeAttribute('src');
    });

    document.addEventListener('keydown', (event) => {
      if (!lightbox.open) return;
      if (event.key === 'ArrowLeft') {
        event.preventDefault();
        showShot(currentShot - 1);
      } else if (event.key === 'ArrowRight') {
        event.preventDefault();
        showShot(currentShot + 1);
      } else if (event.key === 'Escape') {
        closeLightbox();
      }
    });
  }
})();
