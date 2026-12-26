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
        let block = file.effective
        // A local time L maps to the instants t where
        //     t + offset(t) == L
        // i.e. the UTC instant whose local time is L. Candidate instants are
        // near the transitions: for each transition, the local time just
        // before and just after it. Search the transition table, then the
        // footer.
        var candidates: [Int64] = []
        // Past the last transition, the footer governs.
        if let last = transitionTimes.last, let posix {
            candidates += footerCandidates(local: local, posix: posix, after: last)
        }
        // The transition table: for each transition time T, the local time
        // changes at T. A local time L maps to an instant t if
        // t + offset(at t) == L. The candidate instants are the transitions
        // themselves and the instants one second around them.
        for (i, t) in transitionTimes.enumerated() {
            // The offset before and after this transition.
            let beforeType = block.types[Int(block.transitionTypes[max(i - 1, 0)])]
            let afterType = block.types[Int(block.transitionTypes[i])]
            // Candidate: the instant t where t + afterType.utoff == local.
            let cand = local - Int64(afterType.utoff)
            if cand >= t, localTime(at: cand).offset == afterType.utoff,
               Int64(localTime(at: cand).offset) + cand == local {
                candidates.append(cand)
            }
            _ = beforeType
        }
        // Deduplicate and sort.
        var unique: [Int64] = []
        var seen = Set<Int64>()
        for c in candidates.sorted() where !seen.contains(c) {
            seen.insert(c)
            unique.append(c)
        }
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

    /// Candidate instants from the POSIX footer rules for a local time.
    private func footerCandidates(local: Int64, posix: POSTZString, after last: Int64) -> [Int64] {
        // The footer gives the offset at any instant. A local time L maps to
        // instants t where t + offset(t) == L. Check the instants around the
        // year's transitions.
        var out: [Int64] = []
        // Sample the transitions in a range around the local time's year.
        let year = POSTZEvaluator.utcYear(local)
        for y in [year - 1, year, year + 1] {
            for tr in POSTZEvaluator.transitions(inYear: y, tz: posix) {
                let cand = tr.utc
                let r = POSTZEvaluator.offset(at: cand, in: posix)
                if cand + Int64(r.offset) == local {
                    out.append(cand)
                }
            }
        }
        return out
    }

    /// The transition a gapped local time fell into: the first transition
    /// whose local time is greater than L (the clocks jumped over L).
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