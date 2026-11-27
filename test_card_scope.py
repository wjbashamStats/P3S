"""Pins the card-scope comparison check. The card is an arbitrary set of
games, so ranking a team against the others on it says nothing about the
pick; comparisons belong against FBS or a conference."""
import sys, re
sys.path.insert(0, "articles/build")
from qa_card import QA

P = QA.CARD_SCOPE

SHOULD_FLAG = [
    "Bowling Green score 17.5 a game, the lowest figure of any team on this card.",
    "Burgess carries 17.9 times a game, the heaviest workload on this card.",
    "His 3.36 yards per route run is the highest on this card.",
    "The spread between them is six points, the tightest of the three totals.",
    "All four measures land between 52.5 and 54.8, the tightest cluster of the three totals.",
    "They are the hardest matchup any player on this card faces.",
    "No other opponent here is close.",
    "TCU allow the fewest points among the ten teams on these picks.",
    "This is the only pick on the card laying points.",
]
SHOULD_PASS = [
    "Notre Dame grade 93.9 on defence, 1st of 138.",
    "UCLA are 9-2 against the spread, 3rd in the country.",
    "Their run defence grades 64.6, 134th of 138.",
    "Fourteen points between the market and the rating is the widest gap on this board.",
    "Missouri rank 15th in Explosiveness and 22nd in Field Position.",
    "Oklahoma are 3-8 to the Over, 118th.",
    "He has the best yards per route run in the Big 12.",
]

fails = 0
for t in SHOULD_FLAG:
    if not P.search(t):
        print(f"  MISSED: {t}"); fails += 1
for t in SHOULD_PASS:
    m = P.search(t)
    if m:
        print(f"  FALSE POSITIVE: {t}\n              -> {m.group(0)}"); fails += 1
print(f"  card scope: {len(SHOULD_FLAG)+len(SHOULD_PASS)-fails}/{len(SHOULD_FLAG)+len(SHOULD_PASS)} checks passed")
print("PASS" if not fails else "FAIL")
sys.exit(1 if fails else 0)
