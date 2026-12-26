# How the car shapes, paint and part names were taken from the real 2026 cars

None of this is team data. It is what can be read from published photographs and from the public rulebook.

## Shapes

- Source: side-on photographs of all eleven cars on the same piece of track, "FIA F1 Austria 2026" on Wikimedia Commons, looked at in a browser. No photograph is stored here or used as a texture.
- Each picture was fitted with a camera model from things whose size is known: the wheelbase, the tyre diameter and the height of the wheel centres. That puts a grid in metres over the car.
- Outlines were read off the grid by eye: nose, cockpit edge, airbox, spine, fin, sidepod top, shoulder and undercut, floor boards, wing plates. Good to about 2 or 3 cm.
- What the side view cannot show (widths, the inside of the inlet, the diffuser) comes from front, rear and overhead press pictures and descriptions, and is an impression.
- The numbers are in `aerogeo/teams.py`; `export_params.py` writes the ones the app shows to `data/shape.json`.

## Wheels

Seen in close-up photographs: the number and form of the spokes, which cars close the front wheel with a disc, the painted ring, the collar and the colour of the nut. `tools/rings.py` draws the rings. The marks on the Audi spokes are drawn on the dish beside them.

## Paint

- The same photographs, straightened with the depth of these models (`side_map.py`) so that a point on the picture has the coordinates of the paint sheet. Colour fields and the places of the names are good to about 2 cm; `tools/livery.js` holds them.
- Partner names are typeset in common faces. Logos and emblems are left out. Names of alcohol, tobacco and betting companies are left off.
- The number is always 26, after the year. It is not a driver's number.
- The view from above follows the sides over the shoulders. Names on the nose are a selection, not a copy of the real order.
- The Cadillac wore more black on its right side early in the season. This is the version of the summer races, with one pair of wing plates white and the other black.

## Suspension layout

Push rod or pull rod per axle from several publications that agree with each other and with the photographs. They are listed in the app under Sources. Wikipedia alone gives a pull rod for the front of the Red Bull; the others say push rod, which is used here.

## Names of the parts

Names, article numbers and component classes are from the FIA 2026 Formula 1 Regulations, Section C, Issue 17 (28 April 2026). `src/shared/data/Real.luau` holds them.

## What the simulation uses

The aerodynamic model keeps the shape numbers of the original app, so its results still match that app. Only two things changed there: the suspension layouts above and the Mercedes front wing, where one flap moves. The sizes shown beside each part are those of the models drawn here.
