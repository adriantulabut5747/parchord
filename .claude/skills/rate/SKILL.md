---
name: rate
description: Rate finished work from 1 to 10, list every flaw that keeps it below 9, fix them all, and re-rate, looping until it scores 9/10 or higher. Use when the user types /rate, or asks to rate, score or grade an output (an app screen, a page, a game, a design, a piece of UI).
---

# /rate: score it, fix it, repeat until 9/10

The user's own definition: once the output is done, rate it from 1 to 10 and mark
all the flaws that keep it below 9. If the rating is below 9, fix all of those
flaws and rate again. Keep looping until it reaches 9/10.

## 1. Look at the real thing first

Rate what actually renders, never the code or your memory of it.
- Build it and take fresh screenshots of every screen and state (empty, loading,
  active, error, small phone, wide screen). For animation, capture several frames
  or a short sequence.
- If you cannot see something (live site, real device, sound, mic), say so in the
  rating and do not score that part higher than the evidence supports.

## 2. Score each category from 1 to 10

| Category | What a 9 looks like |
|---|---|
| Every element | Each button, label, icon, card and spacing value is deliberate; nothing is placeholder or default |
| UI | Clear hierarchy, consistent type scale, colour and spacing system, aligned grid |
| UX | Obvious next step, few taps, good feedback on every action, no dead ends |
| Animation | Motion has purpose, eases naturally, right duration, no jank or pop-in |
| Textures | Surfaces have depth and material (grain, light, shadow) without noise |
| Smoothness | 60 fps, no layout shift, no stutter on cheap devices |
| Responsiveness | Works on small phones, tablets and desktop; touch targets 48px+ |
| Fun | Something delights or rewards the user; it feels alive, not like a form |
| Uniqueness | Would not be mistaken for another product or a template |
| Creativity | At least one idea nobody would expect, tied to the product's theme |
| Not AI slop | No generic gradient text, stock hero copy, emoji icons, purple-blue default palette, identical rounded cards, filler words like "seamless" or "elevate" |

The overall score is not an average: it can be no higher than the weakest
category plus 1. One 5/10 area holds the whole thing at 6 or below.

## 3. Write the rating

```
Round N: X/10

Category scores: Every element 7, UI 8, UX 6, ...

Flaws holding it below 9:
- [Category] what is wrong, where (screen and element), and what a 9 would do instead
- ...
```

List every flaw, not the top three. Be specific enough that a fix is obvious.

## 4. Fix and loop

- If the score is 9 or higher: stop and report the final rating and what changed.
- If below 9: fix every listed flaw, rebuild, take new screenshots, and rate
  again from step 1 as Round N+1. Repeat until it reaches 9.

## Honesty rules for the loop

- Score as a demanding design lead would, not to end the loop. Never raise a score
  without a visible change behind it.
- Each round must compare against the previous round's screenshots and name what
  improved and what did not.
- Keep tests and the build passing in every round.
- If a flaw cannot be fixed from here (needs a real device, the user's assets, a
  paid service), say so plainly and name what would let it reach 9.
- Report only the final round in full, with a one-line history of earlier scores
  (for example "6 → 7.5 → 8.5 → 9").
