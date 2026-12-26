.pragma library

// Kernels only get a warning: the common update that does nothing until a reboot.
const kernels = ["linux", "linux-lts", "linux-zen", "linux-hardened", "linux-rt"];
const kernel_note = "Kernel and modules. Restart to use.";
const plain = { official: "From the official repos.", aur: "From the AUR. Builds from source." };

// The one-line note on a pending package. `words` lets a style say the two sources its own way.
function note(name, aur, words) {
    if (kernels.indexOf(name) >= 0) return kernel_note;
    return aur ? (words || plain).aur : (words || plain).official;
}
