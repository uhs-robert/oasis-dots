# Bundled fonts

Every `.ttf`/`.otf` here is registered for the whole qs process by `theme/BundledFonts.qml`; the family map in `theme/FontFiles.js` (also what the login greeter registers) decides which load first (the active style and lock skin), and the rest follow after startup, so a new font needs a map entry only if it must be available immediately. Styles refer to them by family name. All are under the SIL Open Font License 1.1, with each licence alongside.

| File | Family | Source | Licence |
| --- | --- | --- | --- |
| PressStart2P-Regular.ttf | Press Start 2P | google/fonts ofl/pressstart2p | OFL-PressStart2P.txt |
| VT323-Regular.ttf | VT323 | google/fonts ofl/vt323 | OFL-VT323.txt |
| Silkscreen-Regular.ttf, Silkscreen-Bold.ttf | Silkscreen | google/fonts ofl/silkscreen | OFL-Silkscreen.txt |
| Exo2-Variable.ttf | Exo 2 | google/fonts ofl/exo2 | OFL-Exo2.txt |
| ShareTechMono-Regular.ttf | Share Tech Mono | google/fonts ofl/sharetechmono | OFL-ShareTechMono.txt |
| Orbitron-Variable.ttf | Orbitron | google/fonts ofl/orbitron | OFL-Orbitron.txt |
| Michroma-Regular.ttf | Michroma | google/fonts ofl/michroma | OFL-Michroma.txt |
| B612Mono-Regular.ttf, B612Mono-Bold.ttf | B612 Mono | google/fonts ofl/b612mono | OFL-B612Mono.txt |
| Oxanium-Regular.ttf, Oxanium-Bold.ttf | Oxanium | google/fonts ofl/oxanium 2.000, cut to static weights (below) | OFL-Oxanium.txt |
| DSEG7Classic-Regular.ttf, DSEG7Classic-Bold.ttf | DSEG7 Classic | keshikan/DSEG v0.46 | OFL-DSEG.txt |
| Jura-Variable.ttf | Jura | google/fonts ofl/jura | OFL-Jura.txt |
| Saira-Variable.ttf | Saira | google/fonts ofl/saira | OFL-Saira.txt |
| BarlowCondensed-Regular.ttf, -Medium, -SemiBold, -Bold | Barlow Condensed | google/fonts ofl/barlowcondensed | OFL-BarlowCondensed.txt |
| ChakraPetch-Medium.ttf, ChakraPetch-Bold.ttf | Chakra Petch | google/fonts ofl/chakrapetch | OFL-ChakraPetch.txt |
| Nunito-Medium.ttf, Nunito-SemiBold.ttf, Nunito-Bold.ttf, Nunito-ExtraBold.ttf | Nunito | google/fonts ofl/nunito 3.602, cut to static weights (below) | OFL-Nunito.txt |
| Inter-Light.ttf, Inter-Regular.ttf, Inter-Medium.ttf, Inter-SemiBold.ttf | Inter | rsms/inter v4.1 (extras/ttf) | OFL-Inter.txt |
| Geist-Variable.ttf, GeistMono-Variable.ttf | Geist, Geist Mono | vercel/geist-font v1.7.2 | OFL-Geist.txt |
| CormorantSC-SemiBold.ttf | Cormorant SC | google/fonts ofl/cormorantsc, Latin subset | OFL-CormorantSC.txt |
| Cinzel-Variable.ttf | Cinzel | google/fonts ofl/cinzel | OFL-Cinzel.txt |
| Belleza-Regular.ttf | Belleza | google/fonts ofl/belleza | OFL-Belleza.txt |
| MPLUSRounded1c-Medium.ttf, MPLUSRounded1c-ExtraBold.ttf | Rounded Mplus 1c | google/fonts ofl/mplusrounded1c, Latin subset | OFL-MPLUSRounded1c.txt |

## Nunito's static files

Qt registers only the default instance of a variable font loaded from a file, and Nunito's is ExtraLight. The files here are static instances instead, and there is no Regular one on purpose: FF7's body text is Medium, which Qt then picks for Normal and Light too. Before adding a variable font, check that its default instance is the only weight you need.

They were made with fontTools 4.69.1 from `Nunito[wght].ttf` (sha256 `bb55a5ca5c2042335b3991af27c4d0705d0ef41cac6164ac737fd8f2a1e85207`), once per weight (`Medium` 500, `SemiBold` 600, `Bold` 700, `ExtraBold` 800):

```
fonttools varLib.instancer 'Nunito[wght].ttf' wght=500 --update-name-table --no-recalc-timestamp -o Nunito-Medium.ttf
```

## Oxanium's static files

Oxanium's variable file also defaults to ExtraLight (see above). TIE sets headings and figures in Regular and Bold, so those are the two files.

They were made with fontTools 4.69.1 from `Oxanium[wght].ttf` (sha256 `2ce01d946e1e1ffc8d7eecfffbda8623bedd63eaf811a20488c4b69af45babb0`), once per weight (`Regular` 400, `Bold` 700):

```
fonttools varLib.instancer 'Oxanium[wght].ttf' wght=400 --update-name-table --no-recalc-timestamp -o Oxanium-Regular.ttf
```
