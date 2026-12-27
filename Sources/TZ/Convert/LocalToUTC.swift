/// How to resolve a local time that maps to zero, one, or two instants
/// (a gap, a unique instant, or an overlap), as RFC 9557 and JavaScript's
/// Temporal define one.
public enum Disambiguation: Sendable {
    /// Pick the compatible instant: the earlier one for an overlap, the
    /// later one for a gap (the transition the local time falls into).
    case compatible
    /// Pick the earlier instant; for a gap, the instant before the transition.
    case earlier
    /// Pick the later instant; for a gap, the instant after the transition.
    case later
    /// Report the gap or overlap as an error instead of picking.
    case reject
}

/// The result of converting a local time to UTC in a zone.
public enum LocalToUTC: Sendable {
    /// The local time maps to exactly one instant.
    case instant(Int64)
    /// The local time falls in a gap (the clocks jumped forward over it): it
    /// maps to no instant. Carries the transition the local time fell into.
    case gap(transition: Int64)
    /// The local time falls in an overlap (the clocks jumped back over it):
    /// it maps to two instants, the earlier and the later.
    case overlap(earlier: Int64, later: Int64)
}

extension Zone {
    /// Convert a local time (seconds since 1970-01-01 UTC as if it were a
    /// UTC instant — the "local wall time" read as a naive count) to UTC.
    ///
    /// The local time is a plain count of seconds; the zone's rules decide
    /// which UTC instant(s) it corresponds to. Every local time maps to zero,
    /// one, or two instants:
    ///
    /// - zero (a gap): the clocks jumped forward over the local time;
    /// - one: the normal case;
    /// - two (an overlap): the clocks jumped back over the local time.
    ///
    /// The `disambiguation` choice picks one of the two for an overlap, or
    /// reports the gap or overlap for `.reject`.
    public func localToUTC(_ local: Int64, choice: Disambiguation) throws -> Int64 {
        switch resolve(local) {
        case .instant(let utc):
            return utc
        case .gap(let transition):
            guard choice != .reject else {
                throw LocalToUTCError.gap(local: local, transition: transition)
            }
            // compatible/earlier/later all resolve a gap to the transition
            // instant itself for the "compatible" reading; earlier picks the
            // instant before, later the instant after.
            switch choice {
            case .earlier: return transition - 1
            case .later: return transition
            default: return transition
            }
        case .overlap(let earlier, let later):
            guard choice != .reject else {
                throw LocalToUTCError.overlap(local: local, earlier: earlier, later: later)
            }
            switch choice {
            case .earlier, .compatible: return earlier
            case .later: return later
            case .reject: return earlier  // unreachable: guarded above
            }
        }
    }

    /// The instants a local time maps to, without a disambiguation choice:
    /// `.instant`, `.gap`, or `.overlap`.
    public func resolve(_ local: Int64) -> LocalToUTC {
        // A local time L maps to the instants t where t + offset(t) == L.
        // The candidate instants are near the transitions that can produce L:
        // a transition T produces an instant t near T only when |t - T| is at
        // most the largest offset change, so only the transitions within a
        // window around L can matter. Find that window with a binary search
        // over the transition table, then check the instants around each
        // transition in the window (one second and one hour on each side, the
        // transition itself, and local - offset for the offset before and
        // after). Each candidate is verified with localTime, so a candidate
        // that does not actually map to L is dropped. This is correct for the
        // table region, the footer region, and the boundary between them,
        // because localTime(at:) is the single source of truth for the offset
        // at any instant.
        var candidates: Set<Int64> = []
        let block = file.effective
        // The candidate for the era the local time falls in: t = local - offset,
        // where offset is the offset in effect at the instant `local` (found by
        // binary search). This candidate is valid for the whole era of that
        // offset, not just near a transition, so it is always checked. (This
        // covers a no-jump transition with a zero offset, where the window
        // below would otherwise miss the candidate.) The verification with
        // localTime drops it if the offset at t differs (a transition between
        // t and local).
        let eraOffset = Int64(localTime(at: local).offset)
        let eraCand = local - eraOffset
        if Int64(localTime(at: eraCand).offset) + eraCand == local {
            candidates.insert(eraCand)
        }
        // The window: a candidate t = local - offset(t) is within maxOff of
        // its transition T only when |local - T| <= 2*maxOff (the offset at
        // the candidate and the offset at the transition can each differ from
        // local by up to maxOff). Add an hour for the one-hour samples.
        var maxOff: Int64 = 0
        for type in block.types {
            maxOff = max(maxOff, Int64(abs(type.utoff)))
        }
        let window = 2 * maxOff + 3600
        // The transitions in [local - window, local + window].
        let lo = Self.lowerBound(transitionTimes, local - window)
        let hi = Self.upperBound(transitionTimes, local + window)
        if lo < hi {
            for i in lo ..< hi {
                let t = transitionTimes[i]
                let beforeType: TZifLocalTimeType
                if i == 0 {
                    beforeType = block.types[0]
                } else {
                    beforeType = block.types[Int(block.transitionTypes[i - 1])]
                }
                let afterType = block.types[Int(block.transitionTypes[i])]
                for cand in [t - 1, t, t + 1, t - 3600, t + 3600,
                             local - Int64(beforeType.utoff), local - Int64(afterType.utoff)] {
                    if Int64(localTime(at: cand).offset) + cand == local {
                        candidates.insert(cand)
                    }
                }
            }
        }
        // The footer governs past the last table transition. Sample the footer
        // transitions in a range around the local time's year and check the
        // instants around each.
        if let last = transitionTimes.last, let posix, local > last {
            let year = POSTZEvaluator.utcYear(local)
            for y in [year - 1, year, year + 1] {
                for tr in POSTZEvaluator.transitions(inYear: y, tz: posix) {
                    let r = POSTZEvaluator.offset(at: tr.utc, in: posix)
                    for cand in [tr.utc - 1, tr.utc, tr.utc + 1, tr.utc - 3600, tr.utc + 3600,
                                 local - Int64(r.offset)] {
                        if Int64(localTime(at: cand).offset) + cand == local {
                            candidates.insert(cand)
                        }
                    }
                }
            }
        }
        let unique = candidates.sorted()
        switch unique.count {
        case 0:
            // No instant maps to this local time: a gap. The transition is
            // the one whose local time jumped over L.
            return .gap(transition: gapTransition(for: local))
        case 1:
            return .instant(unique[0])
        default:
            return .overlap(earlier: unique[0], later: unique[1])
        }
    }

    /// The transition a gapped local time fell into: the first transition
    /// whose local time is greater than L (the clocks jumped over L). For a
    /// local time past the last table transition, the footer governs: the
    /// transition is the first footer transition whose local time is greater
    /// than L.
    private func gapTransition(for local: Int64) -> Int64 {
        let block = file.effective
        for (i, t) in transitionTimes.enumerated() {
            let afterType = block.types[Int(block.transitionTypes[i])]
            // The local time just after this transition.
            let localAfter = t + Int64(afterType.utoff)
            if localAfter > local {
                return t
            }
        }
        // Past the last table transition: the footer governs. Find the first
        // footer transition whose local time is greater than L.
        if let posix {
            let year = POSTZEvaluator.utcYear(local)
            for y in [year - 1, year, year + 1] {
                for tr in POSTZEvaluator.transitions(inYear: y, tz: posix) {
                    let r = POSTZEvaluator.offset(at: tr.utc, in: posix)
                    let localAfter = tr.utc + Int64(r.offset)
                    if localAfter > local {
                        return tr.utc
                    }
                }
            }
        }
        return transitionTimes.last ?? 0
    }
}

public enum LocalToUTCError: Error, CustomStringConvertible {
    case gap(local: Int64, transition: Int64)
    case overlap(local: Int64, earlier: Int64, later: Int64)

    public var description: String {
        switch self {
        case .gap(let local, let transition):
            return "local time \(local) falls in a gap (transition \(transition))"
        case .overlap(let local, let earlier, let later):
            return "local time \(local) falls in an overlap (\(earlier), \(later))"
        }
    }
}