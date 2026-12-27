#!/usr/bin/env python3
"""Generate local-to-UTC conversion cases from the zdump fixtures only.

For every zone and every transition in the 1800–2100 fixture, write a case
one second and one hour on each side of the transition, one in the middle of
each gap, and one in the middle of each overlap, with the answer for each of
`compatible`, `earlier`, `later`, and `reject`.

The rule, in this script's own words (RFC 9557 and JavaScript's Temporal):

  A local time L is a plain count of seconds. The zone's rules decide which
  UTC instant(s) it corresponds to:

    - a unique instant: L falls in a normal stretch, where the offset is
      constant; exactly one UTC instant t has t + offset(t) == L;
    - a gap: the clocks jumped FORWARD over L (spring forward), so no instant
      has t + offset(t) == L. `compatible` takes the LATER instant (the
      transition the local time falls into); `earlier` takes the instant
      before the jump; `later` takes the instant after; `reject` throws;
    - an overlap: the clocks jumped BACK over L (fall back), so TWO instants
      have t + offset(t) == L. `compatible` takes the EARLIER instant;
      `earlier` takes the earlier; `later` takes the later; `reject` throws.

  For a unique instant, all four choices give the same instant.

The answers are derived from the fixtures ONLY — the transition instants and
the offsets on each side — never from this library. A transition line in the
fixture is `<instant> <gmtoff> <isdst> <ABBR>`; the line BEFORE a transition
instant carries the OLD offset, the transition instant's line carries the NEW
offset. A forward jump (new offset > old offset) is a gap; a backward jump
(new offset < old offset) is an overlap; no jump is a unique instant.

For a transition at UTC instant T with old offset O and new offset N:
  - the local time jumps from (T-1+O) to (T+N);
  - a gap (N > O): local times in (T-1+O, T+N) do not exist. The first
    existing local time after the jump is T+N, at instant T. The last
    existing local time before the jump is T-1+O, at instant T-1.
  - an overlap (N < O): local times in [T+N, T-1+O] map to two instants:
    the earlier T' + O == L (i.e. t = L - O, in the old offset, before the
    jump) and the later t = L - N (in the new offset, after the jump).

Output: one file per zone under Tests/ConformanceTests/ConversionCases/,
named `<zone-with-underscores>.cases`. Each line is:

  <local> <compatible> <earlier> <later> <reject>

where `<local>` is the local time as a naive UTC count, and each answer is
the UTC instant that choice returns, or `-` if that choice throws (only
`reject` throws, and only for a gap or overlap).

Usage: scripts/make-conversion-cases.py  (writes the case files)
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIXTURES = os.path.join(ROOT, "Tests/ConformanceTests/Fixtures")
OUT_DIR = os.path.join(ROOT, "Tests/ConformanceTests/ConversionCases")

FROM_1800 = -5364662400  # 1800-01-01T00:00:00Z
TO_2100 = 4102444800  # 2100-01-01T00:00:00Z


def days_from_civil(y, m, d):
    y2 = y - 1 if m <= 2 else y
    era = y2 // 400 if y2 >= 0 else -((-(y2 + 1)) // 400)
    yoe = y2 - era * 400
    doy = (153 * (m + (-3 if m > 2 else 9)) + 2) // 5 + d - 1
    doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468


def epoch(s):
    date, time = s.split("T")
    y, m, d = (int(x) for x in date.split("-"))
    hh, mi, ss = (int(x) for x in time.split(":"))
    return days_from_civil(y, m, d) * 86400 + hh * 3600 + mi * 60 + ss


def parse_fixture(path):
    out = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            parts = line.split()
            if len(parts) < 4:
                continue
            try:
                instant = epoch(parts[0])
                off = int(parts[1])
                dst = int(parts[2])
            except ValueError:
                continue
            out.append((instant, off, dst, parts[3]))
    return out


def transition_pairs(lines):
    """(old_offset, new_offset, transition_instant) triples.

    The fixture lists, for each transition, the instant just before (OLD
    offset) and the transition instant (NEW offset), one second apart.
    """
    pairs = []
    i = 0
    while i + 1 < len(lines):
        before_inst, old_off, _, _ = lines[i]
        trans_inst, new_off, _, _ = lines[i + 1]
        if trans_inst == before_inst + 1:
            pairs.append((old_off, new_off, trans_inst))
            i += 2
        else:
            i += 1
    return pairs


def cases_for_transition(old_off, new_off, trans_inst):
    """Cases around one transition. Returns (local, comp, ear, lat, rej) tuples.

    `comp`/`ear`/`lat`/`rej` are the UTC instant each choice returns, or None
    if that choice throws.
    """
    out = []
    jump = new_off - old_off

    if jump > 0:
        # GAP: clocks jumped forward at trans_inst.
        # Local times in (trans_inst-1+old_off, trans_inst+new_off) do not exist.
        last_before = trans_inst - 1 + old_off  # last existing local before
        first_after = trans_inst + new_off  # first existing local after
        # The transition instant is the first instant after the jump.
        compat = trans_inst  # compatible takes the later instant
        earlier = trans_inst - 1  # the instant before the jump
        later = trans_inst  # the instant after the jump
        reject = None  # throws
        # Cases: one hour before, one second before, the gap middle, one
        # second after, one hour after.
        gap_lo = last_before + 1
        gap_hi = first_after - 1
        mid = (gap_lo + gap_hi) // 2
        for local in [last_before - 3600, last_before - 1, mid,
                      first_after, first_after + 3600]:
            if local <= last_before:
                # Unique instant in the old offset: t = local - old_off.
                t = local - old_off
                out.append((local, t, t, t, t))
            elif local >= first_after:
                # Unique instant in the new offset: t = local - new_off.
                t = local - new_off
                out.append((local, t, t, t, t))
            else:
                # In the gap.
                out.append((local, compat, earlier, later, reject))
    elif jump < 0:
        # OVERLAP: clocks jumped back at trans_inst.
        # Local times in [trans_inst+new_off, trans_inst-1+old_off] map to two
        # instants: earlier t = local - old_off, later t = local - new_off.
        ovl_lo = trans_inst + new_off  # first overlapping local
        ovl_hi = trans_inst - 1 + old_off  # last overlapping local
        mid = (ovl_lo + ovl_hi) // 2
        for local in [ovl_lo - 3600, ovl_lo - 1, mid, ovl_hi + 1, ovl_hi + 3600]:
            if local < ovl_lo:
                # Unique instant BEFORE the overlap: the offset is still the
                # OLD one (the clocks have not jumped back yet), so
                # t = local - old_off.
                t = local - old_off
                out.append((local, t, t, t, t))
            elif local > ovl_hi:
                # Unique instant AFTER the overlap: the clocks have jumped
                # back, so the offset is the NEW one, t = local - new_off.
                t = local - new_off
                out.append((local, t, t, t, t))
            else:
                # In the overlap.
                t_earlier = local - old_off
                t_later = local - new_off
                out.append((local, t_earlier, t_earlier, t_later, None))
    else:
        # NO JUMP: unique instant. All choices give t = local - old_off.
        # The local time around the transition: the transition instant T has
        # local T+old_off (both before and after, since the offset is the same).
        for local in [trans_inst - 1 + old_off - 3600,
                      trans_inst - 1 + old_off - 1,
                      trans_inst - 1 + old_off,
                      trans_inst + old_off,
                      trans_inst + old_off + 3600]:
            t = local - old_off
            out.append((local, t, t, t, t))
    return out


def fmt(v):
    return "-" if v is None else str(v)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    zone_fixtures = sorted(
        f for f in os.listdir(FIXTURES)
        if f.endswith(".txt") and not f.endswith(".footer.txt"))
    count = 0
    for fixture in zone_fixtures:
        zone_base = fixture[:-len(".txt")]
        path = os.path.join(FIXTURES, fixture)
        lines = parse_fixture(path)
        lines = [(i, o, d, a) for (i, o, d, a) in lines
                 if FROM_1800 <= i < TO_2100]
        pairs = transition_pairs(lines)
        cases = []
        for old_off, new_off, trans_inst in pairs:
            cases.extend(cases_for_transition(old_off, new_off, trans_inst))
        seen = set()
        unique = []
        for c in cases:
            if c[0] in seen:
                continue
            seen.add(c[0])
            unique.append(c)
        out_path = os.path.join(OUT_DIR, zone_base + ".cases")
        with open(out_path, "w") as f:
            for local, comp, ear, lat, rej in unique:
                f.write(f"{local} {fmt(comp)} {fmt(ear)} {fmt(lat)} {fmt(rej)}\n")
        count += len(unique)
    print(f"wrote {count} cases for {len(zone_fixtures)} zones")


if __name__ == "__main__":
    main()