# Trading Journal List — Design System (MASTER)

> Generated with `ui-ux-pro-max` intelligence for **Financial Dashboard + Data-Dense Mobile Terminal (Flutter)** and aligned with Spec Section 9.
> **Anti-AI-Slop Manifesto:** No purple/pink gradients, no glowing neon cards, no glassmorphism blur over data, no emoji UI icons, no decorative clutter. Every pixel serves clarity, speed of entry, and trading discipline.

---

## 1. Visual Direction & Mood
- **Archetype:** Institutional Forex/Gold Trading Terminal — calm, high-contrast, scannable in 1 second.
- **Default Theme:** Dark Mode (OLED-friendly obsidian slate, not harsh `#000000`).
- **Light Theme:** Crisp paper-slate with ≥ 4.5:1 text contrast.
- **Elevation:** Flat surfaces separated by `1px` crisp borders rather than heavy drop shadows.

---

## 2. Color Tokens

### Strict Semantic Rule (Spec §9)
- **Green and Red are strictly reserved for P&L (profit/loss) and Stop-Trading HIT banners.**
- Never use green for primary CTA buttons or generic "Save" / "Submit" buttons.
- Always pair P&L colors with `+` / `-` or `▲` / `▼` signs for colorblind accessibility.

### Dark Theme (Default)
| Token | Hex | Usage |
|---|---|---|
| `bgCanvas` | `#090B10` | Main scaffold background |
| `bgSurface` | `#11151E` | Cards, panels, bottom nav, sheets |
| `bgElevated` | `#181E2B` | Text fields, chips, segmented controls |
| `borderSubtle` | `#252D3F` | 1px card & input borders |
| `borderFocus` | `#E5A93C` | Focused input / active selection |
| `textPrimary` | `#F1F5F9` | Primary text & KPI numbers (>15:1) |
| `textSecondary` | `#94A3B8` | Labels, metadata, timestamps (>6.5:1) |
| `textMuted` | `#64748B` | Hints, disabled text, empty calendar cells |
| `brandPrimary` | `#E5A93C` | Refined Bullion Gold — primary CTA, FAB, active tab |
| `brandOnPrimary` | `#0B0D12` | Text/icons on gold buttons (>9:1) |
| `brandSubtle` | `#2B2212` | Subtle gold surface tint for active pills |
| `infoAccent` | `#3B82F6` | Neutral links, chart secondary series, transfer icons |
| `pnlProfit` | `#22C55E` | Positive P&L numbers, win bars, profit calendar cells |
| `pnlProfitBg` | `#11291D` | Subtle profit badge / calendar fill |
| `pnlLoss` | `#EF4444` | Negative P&L numbers, loss bars, loss calendar cells |
| `pnlLossBg` | `#2D1418` | Subtle loss badge / calendar fill |
| `pnlBreakeven` | `#94A3B8` | BE / `0.00` neutral state |
| `pnlBreakevenBg` | `#1E2534` | Subtle BE badge / calendar fill |
| `statusWarn` | `#F59E0B` | Warnings (Over Lot, profit mismatch, Stop-Trading WARN) |
| `statusWarnBg` | `#2B200E` | Warning banner / chip fill |
| `statusHit` | `#DC2626` | Stop-Trading HIT sticky banner |

### Light Theme
| Token | Hex | Usage |
|---|---|---|
| `bgCanvas` | `#F4F6F9` | Main scaffold background |
| `bgSurface` | `#FFFFFF` | Cards, panels, bottom nav |
| `bgElevated` | `#EBEEF4` | Inputs, chips, segmented controls |
| `borderSubtle` | `#D5DCE6` | 1px crisp borders (always visible) |
| `borderFocus` | `#B87D14` | Focused input |
| `textPrimary` | `#0F172A` | Primary text (Slate 900) |
| `textSecondary` | `#475569` | Secondary labels (Slate 600, ≥4.5:1) |
| `textMuted` | `#64748B` | Hints / placeholders |
| `brandPrimary` | `#B87D14` | Deep Bullion Gold (≥4.5:1 on white) |
| `brandOnPrimary` | `#FFFFFF` | Text/icons on gold buttons |
| `brandSubtle` | `#FEF6E6` | Active pill tint |
| `infoAccent` | `#2563EB` | Neutral links & transfers |
| `pnlProfit` | `#15803D` | Profit on light background |
| `pnlProfitBg` | `#DCFCE7` | Profit calendar / badge fill |
| `pnlLoss` | `#DC2626` | Loss on light background |
| `pnlLossBg` | `#FEE2E2` | Loss calendar / badge fill |
| `pnlBreakeven` | `#64748B` | BE / `0.00` |
| `pnlBreakevenBg` | `#E2E8F0` | BE badge fill |
| `statusWarn` | `#D97706` | Warnings |
| `statusWarnBg` | `#FEF3C7` | Warning banner fill |
| `statusHit` | `#B91C1C` | Stop-Trading HIT banner |

---

## 3. Typography
- **Font Family:** `Noto Sans Thai` (bundled / Google Fonts) for all UI & Thai copy.
- **Line Height:** Always `>= 1.4` (Thai above-line vowels and tone marks must never clip).
- **Tabular Figures:** Apply `FontFeature.tabularFigures()` on ALL currency values, lot sizes, prices, R-multiples, percentages, and dates.
- **Type Scale:**
  - `kpiHero`: `28sp`, Bold (`700`), height `1.4`, tabular figures
  - `kpiMedium`: `20sp`, SemiBold (`600`), height `1.4`, tabular figures
  - `titleLarge`: `18sp`, SemiBold (`600`), height `1.45`
  - `titleMedium`: `16sp`, SemiBold (`600`), height `1.45`
  - `body`: `14sp`, Regular (`400`), height `1.5` (minimum body size per Spec §9)
  - `label`: `12sp`, Medium (`500`), height `1.4` (badges, table headers, calendar cells only)

---

## 4. Spacing, Radii & Layout
- **Grid:** Strict `8dp` base (`4`, `8`, `12`, `16`, `20`, `24`, `32`).
- **Radii:** Cards `12dp`, Inputs & Buttons `10dp`, Chips `8dp`, Full pills `999dp`.
- **Touch Targets:** Minimum `48x48dp` for all interactive elements.
- **Responsive Breakpoint:**
  - `< 900dp` (Mobile): Bottom navigation bar with 5 destinations (`ภาพรวม`, `ไม้`, `➕ เพิ่ม`, `ปฏิทิน`, `เพิ่มเติม`). Center `➕ เพิ่ม` button prominently styled in `brandPrimary` for 1-thumb entry.
  - `>= 900dp` (Tablet / Web): Persistent side `NavigationRail` / sidebar + 2-column responsive content grid.
- **Overflow Safety:** Must pass cleanly at `360dp` width with `textScaleFactor = 1.3`. Every dynamic string uses `maxLines` + `TextOverflow.ellipsis` or wraps inside `Expanded`/`Flexible`. Wide tables scroll horizontally.

---

## 5. Icons, Motion & States
- **Icons:** Consistent `Icons.*_rounded` (Material Rounded, 20–24dp). Zero emojis as UI icons.
- **Motion:** Subtle `150–250ms` `Curves.easeOutCubic` transitions for number changes and tab switches. Respect `MediaQuery.disableAnimations`.
- **Required Screen States:**
  1. **Loading:** Shimmer/skeleton placeholders matching final layout.
  2. **Empty:** Clear icon + concise Thai explanation + primary action CTA (e.g., "เพิ่มไม้แรก").
  3. **Error:** Concise Thai error message + "ลองใหม่" button.
