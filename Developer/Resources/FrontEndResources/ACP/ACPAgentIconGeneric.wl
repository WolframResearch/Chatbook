(* The icon of a registered agent without an icon of its own: a terminal window with a prompt, in the ACP toolbar's
   blue. The line widths are relative (Thickness), so the glyph scales with its size. The argument is the size in
   points. *)
Function @ Evaluate @ ToBoxes @ Graphics[
    {
        color @ "Blue_128ED1_7FC7FB",
        Thickness[ 0.09 ],
        CapForm[ "Round" ],
        JoinForm[ "Round" ],
        FaceForm[ None ],
        EdgeForm @ Directive[ color @ "Blue_128ED1_7FC7FB", Thickness[ 0.09 ] ],
        Rectangle[ { 0.75, 1.75 }, { 15.25, 14.25 }, RoundingRadius -> 2.5 ],
        Line @ { { 4.25, 10.25 }, { 6.75, 8 }, { 4.25, 5.75 } },
        Line @ { { 8.75, 5.75 }, { 11.75, 5.75 } }
    },
    AspectRatio      -> Automatic,
    BaselinePosition -> (Center -> Center),
    ImagePadding     -> None,
    ImageSize        -> #1,
    PlotRange        -> { { 0, 16 }, { 0, 16 } },
    PlotRangePadding -> None
]
