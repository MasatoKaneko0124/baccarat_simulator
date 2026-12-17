# Baccarat Simulator UI Design

## Palette

| Hex | Role |
| --- | --- |
| `#071F18` | Deep green-black page background |
| `#0B3D2E` | Classic green felt table surface |
| `#14513D` | Lighter felt accent |
| `#10352B` | Cards and raised content surfaces |
| `#164638` | Inputs and secondary surfaces |
| `#C9A227` | Gold controls, focus states, and highlights |
| `#F5EFE0` | Main cream text and card text on dark surfaces |
| `#B8C8BB` | Secondary text |
| `#48685B` | Dividers and subtle borders |
| `#FF8F86` | PLAYER red |
| `#79A9FF` | BANKER blue |
| `#5BCB84` | TIE and positive result green |
| `#FF8277` | Negative result red |
| `#742B27` | Dark PLAYER banner fill |
| `#1C4D91` | Dark BANKER banner fill |
| `#155A3D` | Dark TIE banner fill |
| `#FFFDF5` | Cream-white playing card face |
| `#C62835` | Traditional red ink for hearts and diamonds |
| `#18212B` | Black suit ink |

The single source of palette values is `lib/ui/casino_theme.dart`.

## Korean baccarat colors

This application uses PLAYER red and BANKER blue to match Korean casino
conventions, including the convention seen at Incheon casinos. This is the
reverse of the international standard, which commonly uses blue for PLAYER and
red for BANKER. The mapping is used consistently in hand panels, win banners,
Big Road markers and legends, and result details. TIE remains green. Card suit
colors are independent: hearts and diamonds are red; spades and clubs are black.

The base colors `#C0392B` for PLAYER and `#2E6FDB` for BANKER were brightened to
`#FF8F86` and `#79A9FF`. These final colors reach at least 4.5:1 against both
the page background and felt: PLAYER is 7.82:1 against `#071F18` and 5.53:1
against `#0B3D2E`; BANKER is 7.33:1 and 5.19:1, respectively.

## Typography

- Use the platform sans-serif stack so Japanese text uses the device's native
  Japanese fallback fonts.
- Keep content text in cream, with muted cream for supporting labels.
- Use bold weights for section headings, scores, and uppercase table labels.
- Keep dense chart and table labels compact, but do not reduce normal body text
  below a readable size.

## Components

- Primary actions use gold fills with deep green text; secondary actions use
  transparent felt surfaces, cream labels, and green borders.
- Cards and settings panels use deep green surfaces, rounded corners, and quiet
  green borders.
- The game table uses the felt color family. PLAYER, BANKER, and TIE banners
  use dark tinted fills with cream text for legibility.
- Playing cards use cream-white faces with dark rank and suit marks; only hearts
  and diamonds use conventional red suit ink.
- Big Road uses red outlined circles for PLAYER, blue outlined circles for
  BANKER, and green tie slashes. Its legend states the same mapping.
- Profit remains green and loss remains red in result summaries and charts.

## Contrast

Use WCAG AA as the target for normal text (at least 4.5:1). Main cream text and
the adjusted PLAYER/BANKER colors are checked against the page and felt surfaces.
Keep banner fills dark enough for cream labels, and use muted text only when it
still remains legible on its surface. Borders may be lower contrast because
they are decorative and do not carry information by themselves.
