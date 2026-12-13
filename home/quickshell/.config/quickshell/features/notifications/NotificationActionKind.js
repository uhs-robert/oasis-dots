.pragma library

// Sorts a notification action into positive, negative or neutral so the Reticle buttons can take a color
// (styles/reticle/widgets/ReticleToast.qml, ReticleNote.qml). Tested by tests/notification_action_kind.js.

const POSITIVE = ["accept", "ok", "yes", "confirm", "allow", "approve", "join", "answer"];
const NEGATIVE = ["reject", "cancel", "decline", "deny", "dismiss", "no", "ignore", "block", "delete", "remove"];
// A negation turns the whole label red, which is how "Don't allow" lands on red although "don't" is in no list.
const NEGATORS = ["not", "never"];

// Whole words only, so "Notify" is not "no". Splitting on every non-letter also splits "accept_all" and "Don't".
function kind_of_text(text) {
    const words = String(text || "").toLowerCase().replace(/n't\b/g, " not").match(/[a-z]+/g) || [];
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
