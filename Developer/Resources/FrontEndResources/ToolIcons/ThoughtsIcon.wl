Function @ Evaluate @ ToBoxes @ Graphics[
    {
        #1,
        AbsoluteThickness[1],
        CapForm["Round"],
        (* The cloud's five lobes: *)
        Circle[{11, 6.9}, 2.4, {-2.556, 0.045}],
        Circle[{13.2, 9.3}, 2.3, {-1.485, 1.854}],
        Circle[{9.6, 11}, 3, {0.17, 3.237}],
        Circle[{4.8, 9.3}, 2.3, {0.662, 4.626}],
        Circle[{7, 6.9}, 2.4, {3.096, 5.697}],
        (* The dots inside it: *)
        Disk[{6, 9.3}, 0.95],
        Disk[{9, 9.3}, 0.95],
        Disk[{12, 9.3}, 0.95],
        (* The trail: *)
        Circle[{3.5, 2.5}, 1],
        Disk[{1.1, 0.8}, 0.75]
    },
    AspectRatio -> Automatic,
    ImagePadding -> 0,
    ImageSize -> {16, 16},
    PlotRange -> {{0, 16}, {0, 16}},
    PlotRangePadding -> None
]
