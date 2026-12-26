"""The eleven cars of 2026. The outlines below (crest and trailing edge of the engine cover, airbox, lower and upper edges of the sidepods,
floor boards, endplates, nose tips) were read by eye off side-on trackside photographs laid over a metre grid, see ../MEASURED.md.
They are good to a few centimetres. Everything the photographs do not show, and all curvature between the points, is an AERO assumption.
Nothing here is team CAD."""
import copy
from .body import sp_defaults, ec_defaults, floor_defaults, diffuser_defaults, SP_X
from .kernel import curve
from .gear import fw_defaults
from .rear import rw_defaults
import numpy as np

NOSE = dict(tip_w=.112, mid_w=.134, tip_drop=.012, mid_drop=.014, tip_z=.135, crown=.70, shoulder=.36, keel=.86)
# half width of a body that narrows early (a deep coke bottle) and of one that carries a ramp back towards the rear tyre
SLIM = [(.93, .672), (1.08, .712), (1.3, .727), (1.6, .717), (1.9, .672), (2.2, .588), (2.5, .450), (2.75, .305), (2.95, .205), (3.12, .145)]
RAMP = [(.93, .672), (1.08, .705), (1.3, .722), (1.6, .718), (1.9, .698), (2.2, .655), (2.5, .575), (2.7, .465), (2.84, .315), (2.95, .215), (3.12, .145)]
ZF = dict(zip(SP_X, [.432, .330, .165, .075, .062, .066, .072, .105, .215, .300]))


def pod(low, deck, width=SLIM, cut=((.93, .06), (1.1, .16), (1.3, .25), (1.6, .25), (1.9, .19), (2.2, .10), (2.5, .05), (2.75, .02), (3.12, .01)), sh=((.93, .018), (1.6, .026), (2.2, .034), (2.6, .036), (2.95, .02), (3.12, .015)), narrow=0., **kw):
    """A sidepod from its outlines. low: lower edge of the flank (x, z), deck: height of its shoulder, width: half width of the car there,
    cut: how far the body turns in beneath the lower edge, sh: how far the shoulder sits inside the widest point."""
    p = sp_defaults()
    x = np.array(SP_X)
    L, K, W, C, H = (curve(sorted(q), .03) for q in (low, deck, width, cut, sh))
    w = W(x) * (1 - narrow * np.clip((x - 1.3) / .8, 0, 1) * np.clip((3.0 - x) / .3, 0, 1))
    zu, zs = L(x), K(x)
    zs = np.maximum(zs, zu + .055)
    tuck = np.interp(x, [.93, 1.3, 1.9, 2.5, 2.95, 3.12], [.018, .055, .036, .020, .014, .010])
    p["ym"], p["ys"], p["yu"] = w, w - H(x), w - tuck
    p["zs"], p["zu"], p["zm"] = zs, zu, zu + (zs - zu) * .56
    p["yf"] = p["yu"] - C(x)
    p["zf"] = np.minimum([ZF[a] for a in SP_X], np.maximum(zu - .022, .060))
    p.update({k: [float(v) for v in p[k]] for k in ("ym", "ys", "yu", "zs", "zu", "zm", "yf", "zf")})
    p.update(kw)
    return p


def mk(base, **kw):
    p = copy.deepcopy(base)
    p.update(kw)
    return p


def sc(pts, k=1., add=0.):
    return [(x, v * k + add) for x, v in pts]


def le(tip):
    """Leading edge of the front wing with its middle at x = tip."""
    return [(0, tip), (.10, tip + .002), (.30, tip * .5 - .5925), (.50, -1.095), (.675, -1.035)]


F, R_, E_, FL, D = fw_defaults(), rw_defaults(), ec_defaults(), floor_defaults(), diffuser_defaults()
END = [(2.95, .445), (3.12, .440)]  # shoulder of every sidepod where it meets the gearbox
UP = [(2.95, .345), (3.12, .370)]   # and its lower edge
WIDE = [(1.71, .102), (1.95, .092), (2.2, .056), (2.45, .024), (2.7, .009), (3.05, .0050), (3.22, .0036)]

TEAMS = {
    # low narrow nose; tall tower ahead of three broad blades; inlet like an upside-down L; undercut to the back; five steps in the crest
    "ferrari": dict(
        nose=mk(NOSE, tip_x=-1.215, tip_w=.098, mid_w=.122, tip_z=.128, crown=.64),
        front_wing=mk(F, le=le(-1.235), ep="ferrari", dive=[(-.88, .262, .200)], f1=sc(F["f1"], 1.06), f2=sc(F["f2"], 1.05)),
        sidepods=pod([(.93, .50), (1.1, .49), (1.3, .395), (1.5, .305), (1.7, .262), (2.0, .240), (2.3, .225), (2.5, .245), (2.75, .315)] + UP,
                     [(.93, .592), (1.3, .594), (1.6, .580), (1.9, .550), (2.2, .505), (2.5, .465), (2.75, .450)] + END, SLIM,
                     ((.93, .08), (1.1, .18), (1.3, .25), (1.6, .24), (1.9, .205), (2.2, .13), (2.5, .05), (2.75, .01), (3.12, .01)),
                     x0=.955, inlet=(.345, .668, .505, .592), hang=.105, sweep=.09, lip=.05, louvres=6, louvre_x=(2.13, 2.49), louvre_s=(.02, .30), louvre_h=.014, louvre_l=.052),
        engine_cover=mk(E_, inlet=(.080, .800, .990), inlet_top=.36, steps=(2.50, 2.59, 2.68, 2.77, 2.85), step_h=.012, hoop=(1.925, .815, .062, .058), gills=(2.13, 2.49, 6, .612, .722), gill_h=.014, gill_l=.052),
        floor=mk(FL, board_style="tower"), diffuser=mk(D, mouse=1.0), rear_wing=mk(R_, ep="ferrari", pod="round", flap="plate"),
        front_suspension=dict(rod="push", antidive=.045), rear_suspension=dict(rod="push", antisquat=.040)),
    # higher, narrow nose on the second element; lower lip of the inlet stands forward; body black below the line; row of louvres on the shoulder
    "mercedes": dict(
        nose=mk(NOSE, tip_x=-1.300, tip_w=.088, mid_w=.116, tip_z=.158, tip_drop=-.026, crown=.60),
        front_wing=mk(F, le=le(-1.310), camber=.092, strakes=0, ep="mercedes", dive=None, moves=(0, 1), a1=sc(F["a1"], 1.06)),
        sidepods=pod([(.93, .50), (1.1, .47), (1.3, .400), (1.5, .330), (1.7, .285), (2.0, .245), (2.3, .225), (2.5, .235), (2.75, .305)] + UP,
                     [(.93, .600), (1.3, .600), (1.6, .592), (1.9, .572), (2.2, .535), (2.5, .490), (2.75, .460)] + END, SLIM,
                     ((.93, .08), (1.1, .18), (1.3, .26), (1.6, .24), (1.9, .205), (2.2, .13), (2.5, .05), (2.75, .01), (3.12, .01)),
                     x0=1.00, inlet=(.350, .655, .462, .600), lip=-.045, sweep=.12, louvres=10, louvre_x=(1.54, 1.98), louvre_s=(.34, .72), louvre_l=.040, extra=(2.06, 2.36, 3, .16, .80, .016, .085),
                     line=[(.9, .60), (1.32, .57), (1.58, .400), (1.75, .352), (2.63, .330), (3.2, .40)]),
        engine_cover=mk(E_, spine=[(1.775, .985), (2.0, .997), (2.3, .970), (2.55, .915), (2.73, .876), (3.0, .834), (3.14, .822), (3.23, .805)], te=(3.23, 3.32), front=1.775, inlet=(.082, .785, .962), hoop=(1.862, .770, .040, .030), gills=None),
        floor=mk(FL, board_style="blades"), diffuser=mk(D, fences=3, wlets=3, mouse=1.0), rear_wing=mk(R_, main=(.230, 5.0, .098), ep="mercedes", dip=.022, pod="slim", flap="winglet"),
        front_suspension=dict(rod="push", antidive=.055), rear_suspension=dict(rod="push", antisquat=.050)),
    # wide top, steep shallow pods that reach the floor; flat trapezoid board; four steps in the crest; no opening in the diffuser wall
    "mclaren": dict(
        nose=mk(NOSE, tip_x=-1.325, tip_w=.104, mid_w=.122, tip_drop=.026, tip_z=.112, crown=.66),
        front_wing=mk(F, le=le(-1.325), ep="mclaren", dive=[(-.92, .322, .300)], a2=sc(F["a2"], 1.05), foot=.895),
        sidepods=pod([(.93, .53), (1.1, .52), (1.25, .455), (1.4, .355), (1.6, .245), (1.85, .150), (2.1, .100), (2.5, .090), (2.68, .150), (2.82, .27)] + UP,
                     [(.93, .600), (1.3, .598), (1.6, .565), (1.9, .490), (2.2, .400), (2.5, .335), (2.72, .335), (2.85, .39)] + END, RAMP,
                     ((.93, .08), (1.1, .18), (1.3, .27), (1.6, .26), (1.9, .15), (2.15, .05), (2.5, .02), (3.12, .01)),
                     x0=1.06, inlet=(.350, .650, .515, .602), lip=.045, sweep=.11, louvres=0),
        engine_cover=mk(E_, spine=[(1.745, 1.000), (2.125, 1.008), (2.4, .970), (2.58, .930), (2.72, .885), (2.87, .853), (3.05, .815), (3.19, .802)], te=(3.19, 3.26), front=1.745, wtop=WIDE, inlet=(.094, .780, .978), inlet_top=.72, steps=(2.58, 2.72, 2.86, 2.99), step_h=.014, gills=(2.26, 2.58, 7, .628, .716), gill_h=.012),
        floor=mk(FL, board_style="panel", slots=7, fence=(2.24, 2.80)), diffuser=mk(D, fences=2, wlets=4, roof=[(2.86, .078), (3.0, .102), (3.2, .148), (3.45, .202), (3.70, .250)]), rear_wing=mk(R_, main=(.218, 4.5, .090), ep="mclaren", pod="round", flap="winglet"),
        front_suspension=dict(rod="push", antidive=.070), rear_suspension=dict(rod="push", antisquat=.060)),
    # wide nose; slim high inlets; flank dives to the floor; straight unbroken crest; the largest diffuser opening; push rod in front
    "redbull": dict(
        nose=mk(NOSE, tip_x=-1.255, tip_w=.116, mid_w=.132, tip_z=.150, tip_drop=-.020, shoulder=.42),
        front_wing=mk(F, le=le(-1.290), a1=sc(F["a1"], .96), alpha=[(0, 0), (.3, 5), (.5, 6), (.675, 4)], camber=.058, ep="redbull", dive=[(-.88, .300, .230)], y0=.106),
        sidepods=pod([(.93, .555), (1.1, .545), (1.2, .490), (1.35, .370), (1.5, .265), (1.7, .160), (1.95, .100), (2.2, .085), (2.5, .090), (2.66, .150), (2.8, .27)] + UP,
                     [(.93, .610), (1.3, .600), (1.6, .558), (1.9, .478), (2.2, .385), (2.5, .315), (2.7, .325), (2.85, .39)] + END, RAMP,
                     ((.93, .10), (1.1, .22), (1.3, .29), (1.6, .235), (1.9, .13), (2.15, .05), (2.5, .02), (3.12, .01)),
                     x0=1.02, inlet=(.340, .690, .545, .615), lip=.10, sweep=.14, rs=.06, louvres=0),
        engine_cover=mk(E_, spine=[(1.72, .985), (2.08, .986), (2.36, .954), (2.61, .890), (2.89, .824), (3.2, .756), (3.28, .740)], te=(3.28, 3.31), front=1.725, wtop=WIDE, inlet=(.092, .775, .965), inlet_top=.74, gills=(2.27, 2.45, 5, .640, .690), gill_h=.008, gill_l=.026),
        floor=mk(FL, board_style="blades", slots=6), diffuser=mk(D, fences=2, wlets=5, mouse=1.5), rear_wing=mk(R_, main=(.210, 3.0, .078), f1=(.150, 23., .09), ep="redbull", pylon="swan", pod="wide", flap="twin"),
        front_suspension=dict(rod="push", antidive=.075), rear_suspension=dict(rod="push", antisquat=.055)),
    # wide tapering nose on the second element; high inlet with its lower lip forward; body on the floor for more than a metre; nine large louvres
    "aston": dict(
        nose=mk(NOSE, tip_x=-1.265, tip_w=.112, mid_w=.132, tip_z=.142, tip_drop=.000, crown=.60, pylon_y=.050),
        front_wing=mk(F, le=le(-1.290), ep="aston", dive=[(-.87, .278, .210)], foot=.895, moves=(0, 1), strakes=1),
        sidepods=pod([(.93, .53), (1.1, .515), (1.2, .440), (1.35, .270), (1.5, .150), (1.7, .105), (2.0, .092), (2.5, .092), (2.68, .130), (2.82, .26)] + UP,
                     [(.93, .600), (1.3, .592), (1.6, .535), (1.9, .462), (2.05, .418), (2.2, .368), (2.5, .300), (2.7, .305), (2.85, .38)] + END, RAMP,
                     ((.93, .10), (1.1, .22), (1.3, .30), (1.5, .20), (1.7, .09), (1.9, .05), (2.5, .02), (3.12, .01)),
                     x0=1.04, inlet=(.352, .660, .535, .604), lip=-.050, sweep=.11, louvres=0),
        engine_cover=mk(E_, spine=[(1.735, .995), (2.125, .997), (2.4, .980), (2.75, .940), (3.19, .870)], te=(3.19, 3.28), front=1.735, inlet=(.080, .790, .972), inlet_top=.36, wneck=sc(E_["wneck"], .95), gills=(1.99, 2.49, 9, .612, .742), gill_h=.017, gill_l=.050),
        floor=mk(FL, board_style="carbon", fence=(2.34, 2.80)), diffuser=mk(D, fences=1, fence_y=(.22, .22), wlets=4, mouse=1.0), rear_wing=mk(R_, main=(.226, 4.5, .092), ep="aston", dip=.026, pod="slim", flap="plate"),
        front_suspension=dict(rod="push", antidive=.080), rear_suspension=dict(rod="push", antisquat=.065)),
    # hooped inlet standing forward; gulley between the pod and the cover; pull rod in front
    "alpine": dict(
        nose=mk(NOSE, tip_x=-1.310, tip_w=.106, mid_w=.140, tip_z=.142, tip_drop=-.014, crown=.72),
        front_wing=mk(F, le=le(-1.310), ep="alpine", strakes=2, dive=[(-.88, .345, .230)], a1=sc(F["a1"], .97)),
        sidepods=pod([(.93, .47), (1.05, .445), (1.2, .405), (1.36, .345), (1.5, .235), (1.62, .175), (1.99, .115), (2.45, .105), (2.66, .150), (2.8, .27)] + UP,
                     [(.93, .600), (1.3, .600), (1.6, .580), (1.9, .535), (2.2, .455), (2.5, .365), (2.7, .345), (2.85, .39)] + END, RAMP,
                     ((.93, .08), (1.1, .17), (1.3, .27), (1.5, .24), (1.7, .16), (2.0, .06), (2.5, .02), (3.12, .01)),
                     x0=.925, inlet=(.345, .662, .452, .602), lip=.030, sweep=.07, gulley=.042, louvres=5, louvre_x=(2.08, 2.40), louvre_s=(.10, .42)),
        engine_cover=mk(E_, spine=[(1.765, .975), (1.98, .985), (2.3, .960), (2.58, .890), (2.86, .823), (3.2, .765), (3.3, .740)], te=(3.30, 3.32), front=1.765, inlet=(.084, .785, .955), gills=None),
        floor=mk(FL, board_style="fin", fence=(2.30, 2.80)), diffuser=mk(D, fences=2, wlets=2), rear_wing=mk(R_, main=(.220, 4.0, .086), ep="alpine", pod="wide", flap=None),
        front_suspension=dict(rod="pull", antidive=.040), rear_suspension=dict(rod="push", antisquat=.035)),
    # drooping nose; larger inlet; rounded drop to the floor; trapezoid board; one step in the crest; pull rod in front
    "williams": dict(
        nose=mk(NOSE, tip_x=-1.310, tip_w=.118, mid_w=.138, tip_z=.112, tip_drop=.018, mid_drop=.018, crown=.74),
        front_wing=mk(F, le=le(-1.310), z=[(0, .112), (.12, .106), (.28, .072), (.48, .088), (.675, .128)], ep="williams", dive=[(-.74, .305, .150)], a2=sc(F["a2"], .95), camber=.070),
        sidepods=pod([(.93, .50), (1.1, .495), (1.2, .450), (1.44, .315), (1.69, .238), (1.98, .180), (2.4, .150), (2.6, .160), (2.75, .220), (2.85, .30)] + UP,
                     [(.93, .598), (1.3, .594), (1.6, .562), (1.9, .500), (2.2, .430), (2.5, .372), (2.72, .360), (2.86, .40)] + END, RAMP,
                     ((.93, .08), (1.1, .18), (1.3, .26), (1.6, .25), (1.9, .17), (2.2, .09), (2.5, .04), (3.12, .01)),
                     x0=.985, inlet=(.345, .680, .440, .597), lip=.070, sweep=.11, gulley=.018, louvres=6, louvre_x=(2.02, 2.36), louvre_s=(.12, .46)),
        engine_cover=mk(E_, spine=[(1.765, .985), (2.4, .970), (2.81, .930), (3.2, .847)], te=(3.20, 3.27), front=1.765, inlet=(.084, .785, .965), steps=(2.40,), step_h=.013, gills=(2.31, 2.56, 6, .640, .712)),
        floor=mk(FL, board_style="panel"), diffuser=mk(D, fences=2, wlets=3), rear_wing=mk(R_, main=(.205, 2.8, .074), f1=(.138, 19., .08), ep="williams", pod="slim", flap="winglet"),
        front_suspension=dict(rod="pull", antidive=.050, chord=.096), rear_suspension=dict(rod="push", antisquat=.045, chord=.094)),
    # rectangular inlet far forward; upright column at the front of the board; winglets on the outside of the endplate
    "haas": dict(
        nose=mk(NOSE, tip_x=-1.330, tip_w=.106, mid_w=.130, tip_drop=.028, tip_z=.108, crown=.68),
        front_wing=mk(F, le=le(-1.325), ep="haas", dive=[(-.95, .300, .300)], foot=.892, camber=.072),
        sidepods=pod([(.93, .48), (1.1, .395), (1.25, .360), (1.4, .318), (1.65, .255), (2.04, .180), (2.33, .145), (2.5, .185), (2.64, .27)] + UP,
                     [(.93, .606), (1.3, .600), (1.6, .580), (1.9, .535), (2.2, .465), (2.5, .400), (2.7, .390), (2.85, .41)] + END, RAMP,
                     ((.93, .08), (1.1, .16), (1.3, .24), (1.6, .25), (1.9, .18), (2.2, .09), (2.5, .04), (3.12, .01)),
                     x0=.880, inlet=(.342, .672, .478, .608), lip=.020, sweep=.05, rs=.06, narrow=.03, louvres=6, louvre_x=(2.05, 2.42), louvre_s=(.15, .48)),
        engine_cover=mk(E_, spine=[(1.765, .980), (2.17, .970), (2.38, .972), (2.6, .930), (2.98, .864), (3.2, .844)], te=(3.20, 3.28), front=1.765, inlet=(.084, .785, .960), steps=(2.20,), step_h=.010, gills=None),
        floor=mk(FL, board_style="column", slots=8, fence=(2.10, 2.82)), diffuser=mk(D, fences=1, fence_y=(.24, .24), wlets=3), rear_wing=mk(R_, main=(.200, 1.8, .060), f1=(.158, 25., .10), f2=(.120, 40., .09), ep="haas", pod="round", flap="plate"),
        front_suspension=dict(rod="push", antidive=.040), rear_suspension=dict(rod="push", antisquat=.040)),
    # largest airbox; inlet like a drooping teardrop; box at the front of the board; upright slits on the cover; push rod in front
    "racingbulls": dict(
        nose=mk(NOSE, tip_x=-1.185, tip_w=.104, mid_w=.126, tip_z=.160, tip_drop=-.010, shoulder=.40),
        front_wing=mk(F, le=le(-1.245), ep="racingbulls", dive=[(-.98, .150, .140)], f1=sc(F["f1"], 1.02)),
        sidepods=pod([(.93, .53), (1.1, .505), (1.2, .435), (1.4, .288), (1.65, .208), (2.03, .160), (2.36, .170), (2.55, .225), (2.7, .29)] + UP,
                     [(.93, .602), (1.3, .596), (1.6, .562), (1.9, .500), (2.2, .428), (2.5, .385), (2.7, .390), (2.85, .41)] + END, RAMP,
                     ((.93, .09), (1.1, .20), (1.3, .29), (1.6, .27), (1.9, .18), (2.2, .09), (2.5, .04), (3.12, .01)),
                     x0=1.01, inlet=(.342, .684, .520, .604), droop=.055, lip=.060, sweep=.12, narrow=.02, louvres=0),
        engine_cover=mk(E_, spine=[(1.735, .995), (2.4, .980), (2.81, .900), (3.25, .810), (3.29, .800)], te=(3.29, 3.30), front=1.735, wtop=sc(WIDE, 1.05), inlet=(.098, .772, .974), inlet_top=.74, wneck=sc(E_["wneck"], 1.06), gills=(2.34, 2.50, 5, .628, .735), gill_h=.009, gill_l=.026),
        floor=mk(FL, board_style="box", slots=6), diffuser=mk(D, fences=2, wlets=5), rear_wing=mk(R_, main=(.214, 3.6, .082), ep="racingbulls", pylon="swan", pod="wide", flap="twin"),
        front_suspension=dict(rod="push", antidive=.055), rear_suspension=dict(rod="push", antisquat=.045)),
    # tall narrow inlets at the very front; body on the floor from the first third; blunt upright tail
    "audi": dict(
        nose=mk(NOSE, tip_x=-1.275, tip_w=.112, mid_w=.128, tip_z=.146, tip_drop=-.012, crown=.64, shoulder=.32),
        front_wing=mk(F, le=le(-1.290), ep="audi", dive=[(-.87, .296, .200)], strakes=1, a2=sc(F["a2"], 1.03)),
        sidepods=pod([(.93, .39), (1.05, .330), (1.16, .240), (1.37, .150), (1.7, .115), (2.04, .108), (2.5, .108), (2.72, .150), (2.84, .28)] + UP,
                     [(.93, .600), (1.2, .592), (1.6, .548), (1.9, .468), (2.2, .395), (2.5, .345), (2.72, .335), (2.86, .39)] + END, RAMP,
                     ((.93, .05), (1.1, .11), (1.3, .14), (1.6, .08), (1.9, .05), (2.5, .02), (3.12, .01)),
                     x0=.900, inlet=(.350, .560, .335, .600), lip=.020, sweep=.16, louvres=0),
        engine_cover=mk(E_, spine=[(1.765, .970), (2.1, .968), (2.42, .933), (2.73, .852), (3.05, .790), (3.19, .745)], te=(3.19, 3.32), front=1.765, inlet=(.090, .782, .950), inlet_top=.80, gills=(2.17, 2.43, 6, .622, .722), gill_h=.012, gill_l=.036),
        floor=mk(FL, board_style="blades"), diffuser=mk(D, fences=2, wlets=3), rear_wing=mk(R_, main=(.222, 4.2, .088), ep="audi", dip=.010, pod="slim", flap="plate"),
        front_suspension=dict(rod="push", antidive=.050), rear_suspension=dict(rod="push", antisquat=.045)),
    # shallow wide inlets; gentle ramp; one long rectangular board; louvres beside the driver's shoulders; five steps in the crest; pull rod in front
    "cadillac": dict(
        nose=mk(NOSE, tip_x=-1.330, tip_w=.108, mid_w=.136, tip_z=.138, tip_drop=-.010, crown=.70),
        front_wing=mk(F, le=le(-1.310), ep="cadillac", dive=[(-.90, .100, .110), (-.68, .100, .110)], a1=sc(F["a1"], 1.02), strakes=2),
        sidepods=pod([(.93, .52), (1.1, .515), (1.2, .480), (1.36, .390), (1.6, .260), (1.95, .205), (2.33, .180), (2.6, .205), (2.77, .285)] + UP,
                     [(.93, .598), (1.3, .588), (1.6, .545), (1.9, .485), (2.2, .425), (2.5, .380), (2.72, .378), (2.86, .41)] + END, RAMP,
                     ((.93, .08), (1.1, .18), (1.3, .26), (1.6, .25), (1.9, .18), (2.2, .10), (2.5, .05), (3.12, .01)),
                     x0=1.00, inlet=(.342, .688, .508, .596), lip=.060, sweep=.12, narrow=.02, louvres=6, louvre_x=(1.49, 1.72), louvre_s=(.30, .66), louvre_l=.036),
        engine_cover=mk(E_, spine=[(1.775, .970), (2.22, .968), (2.44, .940), (2.72, .880), (2.875, .834), (3.06, .820), (3.2, .818)], te=(3.20, 3.28), front=1.775, inlet=(.086, .785, .950), steps=(2.50, 2.61, 2.72, 2.83, 2.94), step_h=.012, gills=(2.34, 2.56, 5, .640, .705)),
        floor=mk(FL, board_style="plate"), diffuser=mk(D, fences=3, wlets=2, kick=.006), rear_wing=mk(R_, main=(.224, 4.4, .088), ep="cadillac", pod="round", flap=None),
        front_suspension=dict(rod="pull", antidive=.070), rear_suspension=dict(rod="push", antisquat=.030)),
}
CATEGORIES = ["nose", "front_wing", "sidepods", "engine_cover", "floor", "diffuser", "rear_wing", "front_suspension", "rear_suspension"]
