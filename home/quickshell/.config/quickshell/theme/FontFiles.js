.pragma library

// Family name to its files in assets/fonts/; keep in step with assets/fonts/README.md.
// A plain JS file so the login greeter, which stages no Style, can register the same fonts.
const family_files = {
    "Press Start 2P": ["PressStart2P-Regular.ttf"],
    "VT323": ["VT323-Regular.ttf"],
    "Silkscreen": ["Silkscreen-Regular.ttf", "Silkscreen-Bold.ttf"],
    "Exo 2": ["Exo2-Variable.ttf"],
    "Share Tech Mono": ["ShareTechMono-Regular.ttf"],
    "Orbitron": ["Orbitron-Variable.ttf"],
    "Michroma": ["Michroma-Regular.ttf"],
    "B612 Mono": ["B612Mono-Regular.ttf", "B612Mono-Bold.ttf"],
    // Static files, as for Nunito below: the variable Oxanium's default weight is ExtraLight.
    "Oxanium": ["Oxanium-Regular.ttf", "Oxanium-Bold.ttf"],
    "DSEG7 Classic": ["DSEG7Classic-Regular.ttf", "DSEG7Classic-Bold.ttf"],
    "Jura": ["Jura-Variable.ttf"],
    "Saira": ["Saira-Variable.ttf"],
    "Barlow Condensed": ["BarlowCondensed-Regular.ttf", "BarlowCondensed-Medium.ttf", "BarlowCondensed-SemiBold.ttf", "BarlowCondensed-Bold.ttf"],
    "Chakra Petch": ["ChakraPetch-Medium.ttf", "ChakraPetch-Bold.ttf"],
    // Static files: from a local variable font Qt registers only the default weight (Nunito's is ExtraLight). Medium is the
    // lightest, so it also answers Normal and Light.
    "Nunito": ["Nunito-Medium.ttf", "Nunito-SemiBold.ttf", "Nunito-Bold.ttf", "Nunito-ExtraBold.ttf"],
    "Inter": ["Inter-Light.ttf", "Inter-Regular.ttf", "Inter-Medium.ttf", "Inter-SemiBold.ttf"],
    "Geist": ["Geist-Variable.ttf"],
    "Geist Mono": ["GeistMono-Variable.ttf"],
    "Cormorant SC": ["CormorantSC-SemiBold.ttf"],
    "Cinzel": ["Cinzel-Variable.ttf"],
    "Belleza": ["Belleza-Regular.ttf"],
    "Rounded Mplus 1c": ["MPLUSRounded1c-Medium.ttf", "MPLUSRounded1c-ExtraBold.ttf"]
};
