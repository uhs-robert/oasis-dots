from evalx import *
import sys
for nm in ("test","sel"):
    for m,pts in ((SHIPPED,[(.6,"A"),(.6,"B"),(.7,"A"),(.7,"B"),(.8,"A"),(.8,"B")]),(BASELINE,[(.02,"A"),(.04,"A"),(.1,"A")]),(str(WORK/"models/c3_drop0.2.onnx"),[(.5,"A"),(.6,"A"),(.6,"B"),(.7,"A"),(.7,"B"),(.8,"A"),(.8,"B"),(.9,"A"),(.9,"B")])):
        if not m: continue   # BASELINE_ONNX unset
        sc=neg_scores(Head(m),nm)
        for thr,r in pts:
            fr=1 if m==BASELINE else 3
            print(nm,Path(m).stem,thr,r,f"{fr}fr",{p or "all":round(neg_rate(sc,thr,fr,r,p),2) for p in ("","val","libri","ami")})
