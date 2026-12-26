import { useState } from 'react';
import { dayOfYear, daysInYear, formatMedium, splitIsoDate } from '../lib/dates';
import '../styles/preview.css';

export interface PreviewDevotional {
  entryDate: string | null;
  topic: string | null;
  scriptureRef: string | null;
  memoryVerse: string | null;
  memoryVerseRef: string | null;
  message: string | null;
  prayer: string | null;
  wisdomShot: string | null;
}

type PreviewTheme = 'light' | 'dark';
type PreviewView = 'reader' | 'home';
type FontPreset = 'small' | 'normal' | 'large';

const FONT_SCALE: Record<FontPreset, number> = {
  small: 0.88,
  normal: 1,
  large: 1.18,
};

/**
 * Renders a devotional inside a mobile frame using the exact colour tokens,
 * typography (Lora + Merriweather Sans), section order and spacing of the
 * Flutter reader app (`DevotionalContent` & `DevotionalCalendarPage`).
 */
export function AppPreview({
  devotional,
  yearFallback,
}: {
  devotional: PreviewDevotional;
  yearFallback?: number;
}) {
  const [theme, setTheme] = useState<PreviewTheme>('light');
  const [view, setView] = useState<PreviewView>('reader');
  const [fontSize, setFontSize] = useState<FontPreset>('normal');

  const iso = devotional.entryDate;
  const parts = iso ? splitIsoDate(iso) : null;
  const year = parts?.year ?? yearFallback ?? new Date().getFullYear();
  const mediumDate = iso ? formatMedium(iso) : 'Date not set';
  const dayPos = iso ? dayOfYear(iso) : null;
  const dayTotal = daysInYear(year);

  const topic = devotional.topic?.trim() ?? '';
  const scriptureRef = devotional.scriptureRef?.trim() ?? '';
  const memoryVerse = devotional.memoryVerse?.trim() ?? '';
  const memoryVerseRef = devotional.memoryVerseRef?.trim() ?? '';
  const message = devotional.message?.trim() ?? '';
  const wisdomShot = devotional.wisdomShot?.trim() ?? '';
  const prayer = devotional.prayer?.trim() ?? '';

  const omittedOptional: string[] = [];
  if (!memoryVerse) omittedOptional.push('Memory verse');
  if (!wisdomShot) omittedOptional.push('Wisdom shot');
  if (!prayer) omittedOptional.push('Prayer');

  return (
    <div className="preview-shell">
      <div className="preview-toolbar">
        <div className="seg" role="group" aria-label="App screen">
          <button
            type="button"
            aria-pressed={view === 'reader'}
            onClick={() => setView('reader')}
          >
            Reader
          </button>
          <button
            type="button"
            aria-pressed={view === 'home'}
            onClick={() => setView('home')}
          >
            Home card
          </button>
        </div>

        <div className="seg" role="group" aria-label="App theme">
          <button
            type="button"
            aria-pressed={theme === 'light'}
            onClick={() => setTheme('light')}
          >
            Light
          </button>
          <button
            type="button"
            aria-pressed={theme === 'dark'}
            onClick={() => setTheme('dark')}
          >
            Dark
          </button>
        </div>

        <div className="seg" role="group" aria-label="Text size">
          <button
            type="button"
            aria-pressed={fontSize === 'small'}
            onClick={() => setFontSize('small')}
            title="Small text (12pt)"
          >
            A-
          </button>
          <button
            type="button"
            aria-pressed={fontSize === 'normal'}
            onClick={() => setFontSize('normal')}
            title="Default text (16pt)"
          >
            A
          </button>
          <button
            type="button"
            aria-pressed={fontSize === 'large'}
            onClick={() => setFontSize('large')}
            title="Large text (20pt)"
          >
            A+
          </button>
        </div>
      </div>

      <div className="phone-bezel" aria-label="Mobile app preview">
        <div
          className="phone-screen"
          data-app-theme={theme}
          style={{ ['--app-scale' as string]: String(FONT_SCALE[fontSize]) }}
        >
          <div className={`phone-status phone-status--${view}`}>
            <span>7:00</span>
            <span className="phone-camera" aria-hidden="true" />
            <span className="phone-status__icons" aria-hidden="true">
              <SignalIcon />
              <BatteryIcon />
            </span>
          </div>

          {view === 'reader' ? (
            <>
              <div className="phone-scroll">
                <div className="reader-header">
                  <div className="reader-appbar">
                    <BackIcon />
                    <div className="reader-appbar__actions">
                      <PlayCircleIcon />
                      <ShareIcon />
                      <JournalIcon />
                    </div>
                  </div>
                  <div className="reader-header__year">{year}</div>
                  {dayPos !== null ? (
                    <div className="reader-header__daypos">
                      Day {dayPos} of {dayTotal}
                    </div>
                  ) : null}
                  <div className="reader-header__date">{mediumDate}</div>
                </div>

                <div className="reader-body">
                  {/* TOPIC */}
                  <section className="reader-section">
                    <div className="reader-label">TOPIC</div>
                    {topic ? (
                      <h4 className="reader-topic">{topic}</h4>
                    ) : (
                      <div className="reader-missing">Topic is required before publishing.</div>
                    )}
                  </section>

                  {/* TODAY'S READING */}
                  <section className="reader-section">
                    <div className="reader-label">
                      <BookIcon />
                      <span>TODAY’S READING</span>
                    </div>
                    {scriptureRef ? (
                      <div className="reader-chip">
                        <span>{scriptureRef}</span>
                        <ArrowOutwardIcon />
                      </div>
                    ) : (
                      <div className="reader-missing">Today’s reading is required before publishing.</div>
                    )}
                  </section>

                  {/* MEMORY VERSE */}
                  {memoryVerse ? (
                    <section className="reader-section">
                      <div className="reader-label">MEMORY VERSE</div>
                      <div className="reader-quote">
                        <p className="reader-quote__text">{memoryVerse}</p>
                        {memoryVerseRef ? (
                          <span className="reader-quote__ref">{memoryVerseRef}</span>
                        ) : null}
                      </div>
                    </section>
                  ) : null}

                  {/* MESSAGE */}
                  <section className="reader-section">
                    <div className="reader-label">MESSAGE</div>
                    {message ? (
                      <p className="reader-prose">{message}</p>
                    ) : (
                      <div className="reader-missing">Message is required before publishing.</div>
                    )}
                  </section>

                  {/* WISDOM SHOT */}
                  {wisdomShot ? (
                    <section className="reader-section">
                      <div className="reader-label">
                        <SparkleIcon />
                        <span>WISDOM SHOT</span>
                      </div>
                      <div className="reader-tinted reader-tinted--wisdom">{wisdomShot}</div>
                    </section>
                  ) : null}

                  {/* PRAYER */}
                  {prayer ? (
                    <section className="reader-section">
                      <div className="reader-label">
                        <PrayerIcon />
                        <span>PRAYER</span>
                      </div>
                      <div className="reader-tinted reader-tinted--prayer">{prayer}</div>
                    </section>
                  ) : null}
                </div>
              </div>

              <div className="reader-fab" title="Write a reflection" aria-hidden="true">
                <EditNoteIcon />
              </div>
              <div className="phone-gesture" aria-hidden="true" />
            </>
          ) : (
            <>
              <div className="phone-scroll">
                <div className="home-appbar">
                  <span className="home-appbar__title">Young Mind Reflection</span>
                  <span className="home-year-pill">
                    {year}
                    <ChevronDownIcon />
                  </span>
                </div>

                <div className="home-body">
                  <div className="today-card">
                    <div className="today-card__kicker">
                      <SunIcon />
                      <span>TODAY</span>
                    </div>
                    <div className="today-card__topic">
                      {topic || 'Untitled devotional'}
                    </div>
                    <div className="today-card__date">{mediumDate}</div>
                    <div className="today-card__cta">
                      <span>Read now</span>
                      <ArrowRightIcon />
                    </div>
                  </div>

                  <div className="selected-card">
                    <div className="selected-card__date">{mediumDate}</div>
                    <div className="selected-card__topic">
                      {topic || 'Untitled devotional'}
                    </div>
                    {scriptureRef ? (
                      <div className="selected-card__ref">{scriptureRef}</div>
                    ) : null}
                    <div className="selected-card__btn">View devotional</div>
                  </div>
                </div>
              </div>

              <div className="home-nav" aria-hidden="true">
                <div className="home-nav__item home-nav__item--active">
                  <span className="home-nav__pill">
                    <JournalIcon />
                  </span>
                  <span>Today</span>
                </div>
                <div className="home-nav__item">
                  <span className="home-nav__pill">
                    <BookIcon />
                  </span>
                  <span>Bible</span>
                </div>
                <div className="home-nav__item">
                  <span className="home-nav__pill">
                    <EditNoteIcon />
                  </span>
                  <span>Journal</span>
                </div>
                <div className="home-nav__item">
                  <span className="home-nav__pill">
                    <SettingsIcon />
                  </span>
                  <span>Settings</span>
                </div>
              </div>
              <div className="phone-gesture phone-gesture--nav" aria-hidden="true" />
            </>
          )}
        </div>
      </div>

      <div className="preview-footnote">
        {view === 'reader'
          ? omittedOptional.length > 0
            ? `Live app preview · Omitted because empty: ${omittedOptional.join(', ')}.`
            : 'Live app preview · Matches the Flutter reader layout.'
          : 'How this entry appears on the Home screen Today card and Calendar selection card.'}
      </div>
    </div>
  );
}

/* Minimal inline Material-style icons so the preview stays dependency-free. */

function BackIcon() {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M19 12H5M12 19l-7-7 7-7" />
    </svg>
  );
}

function PlayCircleIcon() {
  return (
    <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
      <circle cx="12" cy="12" r="10" />
      <polygon points="10 8 16 12 10 16 10 8" fill="currentColor" stroke="none" />
    </svg>
  );
}

function ShareIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
      <circle cx="18" cy="5" r="3" />
      <circle cx="6" cy="12" r="3" />
      <circle cx="18" cy="19" r="3" />
      <line x1="8.59" y1="13.51" x2="15.42" y2="17.49" />
      <line x1="15.41" y1="6.51" x2="8.59" y2="10.49" />
    </svg>
  );
}

function JournalIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
      <path d="M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z" />
      <path d="M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z" />
    </svg>
  );
}

function BookIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20" />
      <path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z" />
    </svg>
  );
}

function ArrowOutwardIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M7 17L17 7M7 7h10v10" />
    </svg>
  );
}

function SparkleIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z" />
    </svg>
  );
}

function PrayerIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M20.84 4.61a5.5 5.5 0 0 0-7.78 0L12 5.67l-1.06-1.06a5.5 5.5 0 0 0-7.78 7.78l1.06 1.06L12 21.23l7.78-7.78 1.06-1.06a5.5 5.5 0 0 0 0-7.78z" />
    </svg>
  );
}

function EditNoteIcon() {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
      <path d="M12 20h9" />
      <path d="M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z" />
    </svg>
  );
}

function SunIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <circle cx="12" cy="12" r="4" />
      <path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41" />
    </svg>
  );
}

function ArrowRightIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M5 12h14M12 5l7 7-7 7" />
    </svg>
  );
}

function ChevronDownIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
      <path d="M6 9l6 6 6-6" />
    </svg>
  );
}

function SettingsIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round">
      <circle cx="12" cy="12" r="3" />
      <path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z" />
    </svg>
  );
}

function SignalIcon() {
  return (
    <svg width="12" height="10" viewBox="0 0 16 12" fill="currentColor">
      <rect x="1" y="8" width="2.5" height="4" rx="0.6" />
      <rect x="5" y="5.5" width="2.5" height="6.5" rx="0.6" />
      <rect x="9" y="3" width="2.5" height="9" rx="0.6" />
      <rect x="13" y="0.5" width="2.5" height="11.5" rx="0.6" />
    </svg>
  );
}

function BatteryIcon() {
  return (
    <svg width="16" height="10" viewBox="0 0 22 12" fill="none" stroke="currentColor" strokeWidth="1.5">
      <rect x="1" y="1.5" width="17" height="9" rx="2" />
      <rect x="3" y="3.5" width="11.5" height="5" rx="1" fill="currentColor" stroke="none" />
      <path d="M20 4.2v3.6" strokeLinecap="round" />
    </svg>
  );
}
