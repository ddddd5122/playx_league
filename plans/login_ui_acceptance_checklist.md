# Login UI Acceptance Checklist

## Visual parity (vs. reference)
- [ ] Hero gradient and glow intensity match reference tone
- [ ] Brand block (`S2 ARENA` + subtitle) matches scale and spacing
- [ ] Main heading `ВОЙДИ / И ПОБЕЖДАЙ` matches size/weight/line-height
- [ ] Supporting text block wraps exactly into 2 lines
- [ ] Stats block has matching radius, border alpha, and vertical rhythm

## Typography
- [ ] RU and EN look consistent (no visible fallback mismatch)
- [ ] Heading style uses stable family + fallback strategy
- [ ] Label `ВОЙТИ ЧЕРЕЗ` keeps uppercase and correct tracking
- [ ] CTA text weight and spacing match target style

## CTA behavior
- [ ] `idle` state: icon + text centered, clean contrast
- [ ] `loading` state: spinner visible, no layout jump
- [ ] `success` state: success icon/text appears smoothly
- [ ] `error` state: retry hint appears and returns to `idle`
- [ ] Tap target height >= 56dp

## Accessibility
- [ ] Google button has semantic label for screen readers
- [ ] Legal text contrast passes readability on dark background
- [ ] Core text remains readable with larger system font
- [ ] No clipped text at small-width devices

## Final QA
- [ ] `flutter analyze lib/main.dart` has no compile errors
- [ ] Login screen checked on at least one physical/virtual Android device
- [ ] Visual diff approved against reference before merge
