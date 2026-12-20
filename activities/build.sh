#!/usr/bin/env bash
# Rebuild the twenty-two draft activities and the root page. Run from the repository root:
#     bash activities/build.sh          demonstrations: no codes asked, no hand-in
#     bash activities/build.sh class    a class runs them: codes asked, hand-in and
#                                       research wording back
#
# Why this exists: the three were built by hand with only --prompt/--out/--title,
# so all three inherited the generator's DEFAULT subtitle -- which welcomes the
# reader to "explore Taylor Series", a topic none of them is about. Keeping the
# real invocation in a file means the next rebuild cannot quietly lose the
# per-activity wording again.
#
# Each has its own --accent so a set of them can be told apart at a glance
# rather than looking like three copies of one page.
set -euo pipefail
cd "$(dirname "$0")/.."

# Shared closing sentences. NOTE the honesty fix: the old default said "Nothing
# is uploaded to the internet", which is false -- the page calls the provider's
# API from the student's browser. What is true is that no copy comes to us until
# the student hands the file in, and that it is posted to no website.
TAIL_CLASS="Type the class passcode at the top of the page and your codes below to begin. Your conversation is saved on this device as you go, and the words you send go through the class's server to Claude, Anthropic's AI, to get replies, and nowhere else. The server keeps no copy of them. When you have finished, download the file and turn it in on the course LMS. This conversation is your coursework. With your permission and your parent's, a copy with your name removed may also be used in a research study at Miami University. Saying yes or no makes no difference to your grade."
# What the pages say while they are demonstrations: no codes to enter, nothing
# handed in, no research use.
TAIL="Type the passcode from your teacher at the top of the page to begin, or press AI Setup to use your own AI key. Your conversation is saved on this device as you go. The words you send go to the AI to get replies, and nowhere else. When you have finished, you can download the conversation as a file."

# The one switch. Demo (the default) builds with --no-codes and the demo TAIL;
# "class" asks for codes again and uses the TAIL_CLASS wording.
MODE="${1:-demo}"

# The activities call Claude through the class's Worker (worker/README.md):
# students type the class passcode at the top of the page and never see a key.
# The demonstrations also show AI Setup, for using your own key instead, and a
# link to teacher.html (decided 23 Nov 2026, after Matrix Explorer). A class
# build keeps AI Setup in the page but not shown, as decided 29 Oct 2026. Each
# links back to the activities page. Set VERBATIM_CLASS_AI to try a build against a Worker on 127.0.0.1.
CLASS_AI="${VERBATIM_CLASS_AI:-https://verbatim-class.ohiomathteacher.workers.dev}"
case "$MODE" in
  demo)  CODES="--no-codes"; OWN="--own-key" ;;
  class) CODES=""; OWN=""; TAIL="$TAIL_CLASS" ;;
  *)     echo "usage: bash activities/build.sh [demo|class]" >&2; exit 2 ;;
esac

# Codes are arbitrary, assigned by the teacher (decided 29 Oct 2026 for
# Mariemont): not student numbers, so a code carries nothing about the student.
# This replaces the Chengdu rule of 15 Sep, the last five digits of the student
# number, which ended when Chengdu moved to Alkimi.
CODEHINT="Type the code your teacher gave you. Do not type your name anywhere on this page."

# The one content item in survey.json, helped_learn, asks whether the activity
# "helped me learn calculus concepts better" -- wrong for the spider (no
# calculus), and too vague for the rest. Each page gets
# survey.json with that item reworded to name what its activity is about;
# every other question stays as written. The id is kept, so the answers still
# line up across pages.
#
# The activities ask only the four exit questions about the activity itself
# (decided 29 Oct 2026): routine feedback to improve the activity. The six
# background items on AI use outside the class are dropped here, not in
# survey.json, so the root page keeps all ten.
EXIT_IDS="alone_or_with helped_learn attitude_after comments"
SURVEYS="$(mktemp -d)"
PROMPTS="$(mktemp -d)"
trap 'rm -rf "$SURVEYS" "$PROMPTS"' EXIT
learn_survey() {  # name, en -> path of the exit questions, helped_learn reworded
  python3 -I - "$SURVEYS/$1.json" "$2" "$EXIT_IDS" <<'EOF'
import json, sys
out, en, keep = sys.argv[1], sys.argv[2], sys.argv[3].split()
spec = json.load(open("survey.json", encoding="utf-8"))
qs = spec["questions"] if isinstance(spec, dict) else spec
hit = [q for q in qs if q["id"] == "helped_learn"]
assert len(hit) == 1, "survey.json no longer has exactly one helped_learn item"
hit[0]["en"] = en
kept = [q for q in qs if q["id"] in keep]
assert [q["id"] for q in kept] == keep, "survey.json no longer has the four exit questions in order"
if isinstance(spec, dict):
    spec["questions"] = kept
else:
    spec = kept
json.dump(spec, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
EOF
  echo "$SURVEYS/$1.json"
}

# Every activity's instructions to the AI carry the same child-safety paragraph
# (decided 29 Oct 2026; Anthropic's guidelines for organizations serving minors).
# It lives once, in activities/prompts/_safety-paragraph.txt, and goes in as the
# second paragraph after the marker, so the 60-word reminder stays last. The copy
# keeps the prompt's file name, which is the prompt id recorded in the session.
SAFETY=activities/prompts/_safety-paragraph.txt
safe_prompt() {  # prompt path -> path of the same prompt with the safety paragraph
  python3 -I - "$1" "$SAFETY" "$PROMPTS/$(basename "$1")" <<'EOF'
import sys
src, safety, out = sys.argv[1:]
marker = "------- BEGIN PROMPT HERE -------"
raw = open(src, encoding="utf-8").read()
para = open(safety, encoding="utf-8").read().strip()
assert raw.count(marker) == 1, f"{src}: expected the prompt marker exactly once"
head, body = raw.split(marker)
first, sep, rest = body.lstrip("\n").partition("\n\n")
assert sep and first.startswith("You are"), f"{src}: no opening paragraph after the marker"
open(out, "w", encoding="utf-8").write(f"{head}{marker}\n{first}\n\n{para}\n\n{rest}")
EOF
  echo "$PROMPTS/$(basename "$1")"
}
capture() {  # make_session_capture.py, with any --prompt given the safety paragraph
  local args=()
  while [ $# -gt 0 ]; do
    if [ "$1" = --prompt ]; then args+=(--prompt "$(safe_prompt "$2")"); shift 2
    else args+=("$1"); shift; fi
  done
  python3 make_session_capture.py "${args[@]}"
}

# One color for each tab on activities/index.html, so the page color says the
# topic, and one drawing for each activity, so no two pages look alike (23 Nov
# 2026). The drawings set the scene and never show an answer.
LIMITS='#b8862f'; DERIVATIVES='#3a6ea5'; EXTREMA='#7a5aa0'; INTEGRATION='#3f8f5f'; DE='#b0506a'
for pair in "limits $LIMITS" "derivatives $DERIVATIVES" "extrema $EXTREMA" "integration $INTEGRATION" "de $DE"; do
  set -- $pair
  grep -qF "#tab-$1 { --c: $2; }" activities/index.html \
    || { echo "activities/index.html: the $1 tab is not $2" >&2; exit 1; }
done


# Activities 5-8 are alternatives for the same slot, so they share one wording.
CHAIN_EN="This assignment helped me understand how one rate of change can be built from two others (the chain rule)."

capture \
  --prompt activities/prompts/1-pendulum-approximation.txt \
  --out activities/activity-1-pendulum.html \
  --survey "$(learn_survey pendulum "This assignment helped me understand how to decide when an approximation is good enough.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#9a5734' \
  --wallpaper activities/wallpaper/pendulum.svg --tint "$LIMITS" \
  --title    "How small is small enough?" \
  --subtitle "Welcome! Today you will work out how far a pendulum can be pulled aside before the usual formula stops being good enough — and find that the answer depends entirely on what the pendulum is for. $TAIL"

capture \
  --prompt activities/prompts/2-scaling-square-cube.txt \
  --out activities/activity-2-scaling.html \
  --survey "$(learn_survey scaling "This assignment helped me understand how weight and strength change when something is made bigger.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#7a5c1f' \
  --wallpaper activities/wallpaper/scaling.svg --tint "$LIMITS" \
  --title    "Why can't a spider be the size of a horse?" \
  --subtitle "Welcome! Today you will work out why a spider the size of a horse would collapse under its own weight — no calculus, just what happens to weight and to leg thickness when you make something bigger. $TAIL"

capture \
  --prompt activities/prompts/3-speedometer-limits.txt \
  --out activities/activity-3-speedometer.html \
  --survey "$(learn_survey speedometer "This assignment helped me understand what speed at a single instant means.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#3f5f7a' \
  --wallpaper activities/wallpaper/speedometer.svg --tint "$LIMITS" \
  --title    "What does the speedometer mean?" \
  --subtitle "Welcome! Today you will work out how you would check that a speedometer really does read 60 km/h, using only a stopwatch and distance markers — and what happens as the interval you measure over gets shorter and shorter. $TAIL"

capture \
  --prompt activities/prompts/5-record-chain-rule.txt \
  --out activities/activity-5-record.html \
  --survey "$(learn_survey record "$CHAIN_EN")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#6b4a6e' \
  --wallpaper activities/wallpaper/record.svg --tint "$DERIVATIVES" \
  --title    "Why was the last song the worst?" \
  --subtitle "Welcome! Today you will work out why the last song on a vinyl record sounded worse than the first one. Then you will find out why the engineers who designed the compact disc made it change speed as it plays. $TAIL"

# The three below are chain-rule alternatives to the record activity rather than
# three more slots in the term: Zheng's set runs about a month apart and activity
# 4 is already the record. They are built so the choice can be made by trying
# them, and they carry the same codehint because they would run in the same set.

capture \
  --prompt activities/prompts/6-gears-chain-rule.txt \
  --out activities/activity-6-gears.html \
  --survey "$(learn_survey gears "$CHAIN_EN")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#2f6f6a' \
  --wallpaper activities/wallpaper/gears.svg --tint "$DERIVATIVES" \
  --title    "Why does the same pedalling give you different speeds?" \
  --subtitle "Welcome! Today you will work out how far one turn of the pedals takes you, and how fast that makes you go. Then you will decide what to change when the hill gets too steep to pedal at all. $TAIL"

capture \
  --prompt activities/prompts/7-uphill-chain-rule.txt \
  --out activities/activity-7-uphill.html \
  --survey "$(learn_survey uphill "$CHAIN_EN")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#6a7a2f' \
  --wallpaper activities/wallpaper/uphill.svg --tint "$DERIVATIVES" \
  --title    "How much colder does it get when you walk uphill?" \
  --subtitle "Welcome! Today you will work out how much colder it is at the top of a trail, and then how much colder it gets for every kilometre you walk. Those are two different numbers, and working out why is today's task. $TAIL"

capture \
  --prompt activities/prompts/8-clock-chain-rule.txt \
  --out activities/activity-8-clock.html \
  --survey "$(learn_survey clock "$CHAIN_EN")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#8a3f52' \
  --wallpaper activities/wallpaper/clock.svg --tint "$DERIVATIVES" \
  --title    "How does one swing of a pendulum become an hour?" \
  --subtitle "Welcome! Today you will work out how a clock turns one swing of a pendulum, about one a second, into a hand that goes round once in twelve hours. Then you will find out what happens to the clock if the pendulum runs slightly fast. $TAIL"

# Rates in context, and maxima, minima and shape: added 29 Oct 2026 (the launch
# angle one was dropped the same day: it needed the projectile formula). Each survey's topic question names that activity's own topic.

capture \
  --prompt activities/prompts/9-growth-races-lhopital.txt \
  --out activities/activity-9-growth.html \
  --survey "$(learn_survey growth "This assignment helped me understand how to compare two quantities that both grow without bound (L'Hôpital's rule).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#3d6b8f' \
  --wallpaper activities/wallpaper/growth.svg --tint "$LIMITS" \
  --title    "Which grows faster in the end?" \
  --subtitle "Welcome! Today you will race two quantities that both grow without bound and work out which one wins in the end. Their sizes will not settle it, but how fast each one grows will. $TAIL"

capture \
  --prompt activities/prompts/10-sprinter-splits.txt \
  --out activities/activity-10-sprinter.html \
  --survey "$(learn_survey sprinter "This assignment helped me understand what a derivative means in context, with its units.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#8a5a2b' \
  --wallpaper activities/wallpaper/sprinter.svg --tint "$DERIVATIVES" \
  --title    "When was the sprinter fastest?" \
  --subtitle "Welcome! Today you will use the times a sprinter passed each 10-metre mark to work out when they were fastest, and what a table of times can and cannot tell you about speed. $TAIL"

capture \
  --prompt activities/prompts/11-streetlight-shadow.txt \
  --out activities/activity-11-shadow.html \
  --survey "$(learn_survey shadow "This assignment helped me understand how the speed of one thing can follow from the speed of another (related rates).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#556b2f' \
  --wallpaper activities/wallpaper/shadow.svg --tint "$DERIVATIVES" \
  --title    "How fast does your shadow move?" \
  --subtitle "Welcome! Today you will walk away from a streetlight, on paper, and work out how fast the tip of your shadow moves. The answer may surprise you. $TAIL"

capture \
  --prompt activities/prompts/12-cone-cup.txt \
  --out activities/activity-12-cup.html \
  --survey "$(learn_survey cup "This assignment helped me understand how a steady rate of filling can give a changing rate of rise (related rates).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#7b3f7a' \
  --wallpaper activities/wallpaper/cup.svg --tint "$DERIVATIVES" \
  --title    "Why does the cup fill fast, then slowly?" \
  --subtitle "Welcome! Today you will pour water into a cone-shaped cup at a steady rate and work out why the level rises quickly at first and then slows down. $TAIL"

capture \
  --prompt activities/prompts/13-speed-camera-mvt.txt \
  --out activities/activity-13-camera.html \
  --survey "$(learn_survey camera "This assignment helped me understand what the Mean Value Theorem guarantees, and what it does not.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#2f5e8a' \
  --wallpaper activities/wallpaper/camera.svg --tint "$EXTREMA" \
  --title    "Can a camera prove you were speeding?" \
  --subtitle "Welcome! Today you will decide whether two cameras that only time a car can prove it broke the speed limit, and what has to be true for that proof to work. $TAIL"

capture \
  --prompt activities/prompts/15-still-rising.txt \
  --out activities/activity-15-rising.html \
  --survey "$(learn_survey rising "This assignment helped me understand what the first and second derivatives say about how something is changing.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#4a6a5a' \
  --wallpaper activities/wallpaper/rising.svg --tint "$EXTREMA" \
  --title    "Still rising, but more slowly" \
  --subtitle "Welcome! Today you will take a sentence from the news about prices and work out exactly what it says about a function and its derivatives. $TAIL"

capture \
  --prompt activities/prompts/16-soup-can.txt \
  --out activities/activity-16-can.html \
  --survey "$(learn_survey can "This assignment helped me understand how to set up and solve an optimization problem, and what a model leaves out.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#6a5a8a' \
  --wallpaper activities/wallpaper/can.svg --tint "$EXTREMA" \
  --title    "Why are soup cans that shape?" \
  --subtitle "Welcome! Today you will design a can that holds a fixed amount using as little metal as possible, and then work out why real cans are not that shape. $TAIL"

# Sources (Todd, 20 Dec 2026): each activity taken from someone else's material names it in
# --footer, shown at the foot of the page. 17-22 come from Zheng's Engineering Calculus I sheet
# (WeChat, 20 Oct 2026); 23-24 from the AP Calculus CED that Mr. Phelps sent on 31 Oct 2026.
# The Fundamental Theorem and improper integrals: six engineering activities
# added 30 Oct 2026 from the Engineering Calculus I sheet. Each survey's topic
# question names that activity's own topic.

capture \
  --prompt activities/prompts/17-ev-energy.txt \
  --footer "Adapted from classroom materials by Zheng Yang (Engineering Calculus I, 2026)." \
  --out activities/activity-17-ev.html \
  --survey "$(learn_survey ev "This assignment helped me understand how a total, like the energy in a battery, is built up from a rate (the Fundamental Theorem of Calculus).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#2f6a4f' \
  --wallpaper activities/wallpaper/ev.svg --tint "$INTEGRATION" \
  --title    "Can an Electric Vehicle Recover Enough Energy to Make It Home?" \
  --subtitle "Welcome! Today you will work out whether braking downhill puts enough energy back for an electric car to reach the next charger, and why ending with more energy than you started with may not be enough. $TAIL"

capture \
  --prompt activities/prompts/18-fan-cooling.txt \
  --footer "Adapted from classroom materials by Zheng Yang (Engineering Calculus I, 2026)." \
  --out activities/activity-18-fan.html \
  --survey "$(learn_survey fan "This assignment helped me understand how a rate adds up to a total, and how to keep that total under a limit (the Fundamental Theorem of Calculus).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#8a4a2f' \
  --wallpaper activities/wallpaper/fan.svg --tint "$INTEGRATION" \
  --title    "A Smart Cooling System: When Should the Fan Turn On?" \
  --subtitle "Welcome! Today you will work out how much heat a computer chip gains as it works, and choose when a cooling fan should switch on to keep it safe. $TAIL"

capture \
  --prompt activities/prompts/19-robot-motion.txt \
  --footer "Adapted from classroom materials by Zheng Yang (Engineering Calculus I, 2026)." \
  --out activities/activity-19-robot.html \
  --survey "$(learn_survey robot "This assignment helped me understand how velocity determines distance travelled (the Fundamental Theorem of Calculus), and why equal distances can mean very different motion.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#4f5a8a' \
  --wallpaper activities/wallpaper/robot.svg --tint "$INTEGRATION" \
  --title    "Design Smooth Robot Motion: Fast, Safe, or Energy-Efficient?" \
  --subtitle "Welcome! Today you will compare ways a robot arm could carry a delicate part 2 metres in 5 seconds, and decide what the best way even means. $TAIL"

capture \
  --prompt activities/prompts/20-battery-charging.txt \
  --footer "Adapted from classroom materials by Zheng Yang (Engineering Calculus I, 2026)." \
  --out activities/activity-20-battery.html \
  --survey "$(learn_survey battery "This assignment helped me understand how something can go on forever and still add up to a finite total (improper integrals).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#6f6a2a' \
  --wallpaper activities/wallpaper/battery.svg --tint "$INTEGRATION" \
  --title    "Will a Battery Ever Finish Charging?" \
  --subtitle "Welcome! Today you will work out whether a charger that never quite stops can deliver an unlimited amount of energy, and decide when it makes sense to unplug. $TAIL"

capture \
  --prompt activities/prompts/21-deep-space.txt \
  --footer "Adapted from classroom materials by Zheng Yang (Engineering Calculus I, 2026)." \
  --out activities/activity-21-space.html \
  --survey "$(learn_survey space "This assignment helped me understand when a total collected over an endless journey stays finite (improper integrals).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#3a4f6f' \
  --wallpaper activities/wallpaper/space.svg --tint "$INTEGRATION" \
  --title    "Can a Spacecraft Communicate Across an Infinite Distance?" \
  --subtitle "Welcome! Today you will follow a space probe as it travels away from Earth and work out whether the total signal Earth receives can grow without limit. $TAIL"

capture \
  --prompt activities/prompts/22-failure-risk.txt \
  --footer "Adapted from classroom materials by Zheng Yang (Engineering Calculus I, 2026)." \
  --out activities/activity-22-risk.html \
  --survey "$(learn_survey risk "This assignment helped me understand how a rare but severe outcome can make an average loss infinite (improper integrals).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#7a2f3f' \
  --wallpaper activities/wallpaper/risk.svg --tint "$INTEGRATION" \
  --title    "The Million-Dollar Engineering Failure: How Much Safety Is Enough?" \
  --subtitle "Welcome! Today you will work out the average cost of rare but severe failures, and decide whether a company should pay for better safety controls. $TAIL"

# Differential equations: the two BC topics of AP Unit 7, Euler's method and
# logistic models, added 31 Oct 2026 for Mariemont from the Course and Exam
# Description Mr. Phelps sent.

capture \
  --prompt activities/prompts/23-euler-coffee.txt \
  --footer "Based on College Board's AP Calculus AB and BC Course and Exam Description (effective fall 2020), Unit 7, topic 7.5. The coffee setting is ours." \
  --out activities/activity-23-coffee.html \
  --survey "$(learn_survey coffee "This assignment helped me understand how to estimate a solution to a differential equation one step at a time (Euler's method).")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#6a4a2f' \
  --wallpaper activities/wallpaper/coffee.svg --tint "$DE" \
  --title    "Why did the coffee get colder than the room?" \
  --subtitle "Welcome! Today you will predict how a cup of coffee cools, one step at a time, using only how fast it is cooling right now. Then you will find out why one big step can give an answer that makes no sense. $TAIL"

capture \
  --prompt activities/prompts/24-logistic-virus.txt \
  --footer "Based on College Board's AP Calculus AB and BC Course and Exam Description (effective fall 2020), Unit 7: its computer-virus question and topic 7.9." \
  --out activities/activity-24-virus.html \
  --survey "$(learn_survey virus "This assignment helped me understand what a logistic differential equation says about growth, its limit and when it is fastest, without solving it.")" \
  $CODES --class-ai "$CLASS_AI" $OWN --home-url index.html --voice \
  --codehint "$CODEHINT" \
  --accent '#2f6a7a' \
  --wallpaper activities/wallpaper/virus.svg --tint "$DE" \
  --title    "How far can a computer virus spread?" \
  --subtitle "Welcome! Today you will follow a virus through a school's computer network and work out how far it spreads, and when it spreads fastest, from the equation for its rate alone. $TAIL"

# The Taylor series page at the root of the site, the one linked as "Try it".
# Built here so its wording is written down too; --section S4 is what it has
# always carried. Run last only because it rewrites the root setup.html, not
# activities/setup.html.
capture \
  --out index.html \
  --section S4 $CODES \
  --subtitle "Welcome! In this activity, you'll explore Taylor series with generative AI. You'll need to set up an AI below to get started. Your conversation is saved as you go. Your messages go to the AI provider to get replies, and nowhere else. When you've finished, you can download your conversation as a file."

echo
echo "Rebuilt twenty-two activities and the root page ($MODE). Note that each run also rewrites activities/setup.html"
echo "(the browser builder ships beside the activity), so the last one wins there."
