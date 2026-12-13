.pragma library

// Sorts a notification action into positive, negative or neutral, and names the button edge color for it.
// The Reticle toast and center note use it (styles/reticle/widgets/ReticleToast.qml, ReticleNote.qml); it lives in
// ui/keys/ because both styles import it and styles may not import features/. Tested by tests/action_kind.js.

const POSITIVE = ["accept", "ok", "yes", "confirm", "allow", "approve", "join", "answer"];
const NEGATIVE = ["reject", "cancel", "decline", "deny", "dismiss", "no", "ignore", "block", "delete", "remove"];
// A negation turns the whole text red, so "Don't allow" is red although "don't" is in no list and "Don't block" stays
// red (the owner accepted that). "dont" is the apostrophe-less spelling an identifier such as dont_allow uses.
const NEGATORS = ["not", "never", "dont"];

// Whole words only, so "Notify" is not "no". Splitting on every non-letter also splits "accept_all". Both the
// straight and the curly apostrophe end a contraction such as "Don't" or "Don’t".
function kind_of_text(text) {
    const words = String(text || "").toLowerCase().replace(/n['’]t\b/g, " not").match(/[a-z]+/g) || [];
    // Red wins on a mixed text such as "Don't allow".
    if (words.some(w => NEGATIVE.includes(w) || NEGATORS.includes(w))) return "negative";
    if (words.some(w => POSITIVE.includes(w))) return "positive";
    return "neutral";
}

// The label decides. The identifier is the fallback only when the label matches neither list.
function classify(identifier, text) {
    const by_label = kind_of_text(text);
    return by_label !== "neutral" ? by_label : kind_of_text(identifier);
}

// The edge color for a button: green, red or "transparent" (no edge). `pal` is Style.pal, which a pragma library
// cannot import.
function edge_for(identifier, text, pal) {
    const kind = classify(identifier, text);
    return kind === "positive" ? pal.green : kind === "negative" ? pal.red : "transparent";
}
