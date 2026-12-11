.pragma library

// Matches "Current session: 15% used · resets Aug 31, 11pm (America/New_York)", the dash
// variant, and extra clauses before the reset ("6% used · day 1 of 7 · resets ...").
// The reset clause is optional so a line with no reset still parses.
const line_pattern = /^(Current [^:]+):\s*(\d+)%\s*used(?:.*?[·-]\s*resets\s*(.+))?.*$/;

// The `claude -p /usage` result text to [{ label, percent, resets }], one per usage line.
function parse(result_text) {
    const out = [];
    for (const line of (result_text || "").split("\n")) {
        const m = line_pattern.exec(line.trim());
        if (!m) continue;
        out.push({ label: m[1], percent: parseInt(m[2]), resets: m[3] ? m[3].trim() : "" });
    }
    return out;
}
