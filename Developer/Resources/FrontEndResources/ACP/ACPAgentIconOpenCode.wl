(* OpenCode's logo (https://opencode.ai/brand): a 240 x 300 frame with a 60 wide stroke, whose inside is shaded below its
   top third, in the colors of its light and dark logo files. The argument is the width in points (16 gives its smallest
   size, 16 x 20). *)
Function @ Evaluate @ ToBoxes @ Graphics[
    {
        LightDarkSwitched[ RGBColor[ "#D2D2D2" ], RGBColor[ "#4B4B4B" ] ],
        Rectangle[ { 60, 60 }, { 180, 180 } ],
        LightDarkSwitched[ RGBColor[ "#1F1F1F" ], RGBColor[ "#EEEEEE" ] ],
        FilledCurve @ {
            { Line @ { { 0, 0 }, { 240, 0 }, { 240, 300 }, { 0, 300 } } },
            { Line @ { { 60, 60 }, { 180, 60 }, { 180, 240 }, { 60, 240 } } }
        }
    },
    AspectRatio      -> Automatic,
    BaselinePosition -> (Center -> Center),
    ImagePadding     -> None,
    ImageSize        -> #1,
    PlotRange        -> { { 0, 240 }, { 0, 300 } },
    PlotRangePadding -> None
]
