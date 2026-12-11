(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`ChatbookTests`", FileNameJoin @ { DirectoryName @ $TestFileName, "Common.wl" } ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "GetDefinitions"
]

VerificationTest[
    Needs[ "Wolfram`Chatbook`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "LoadContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* Tests for the agents' icons (ACP/AgentIcons.wl; see docs/acp-window.md, "The agent's icon"): the built-in icons as
   the shipped front end resources (FrontEnd/TextResources/ChatbookResources.tr, read without a front end), the icon of
   each kind of agent (built-in, custom with an image, other), decoding a custom icon once, importing a custom icon
   from a file, and ACPChat.nb's
   "ACPAgentIcon" template. No front end: the configuration entries of custom agents are mocked (acpAgentConfigEntry). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-LoadACPContext"
]

VerificationTest[
    (* CI runs every test file in one kernel and one context *)
    ClearAll[ iconResource, iconResourceBoxes, iconTestFile, iconRaster, iconPixel, kernelSymbolsQ, withConfigEntries ];

    $iconTestDirectory = CreateDirectory[ ];

    (* a shipped front end resource ("ACPAgentIcon" <> name) *)
    iconResource[ name_String ] := Lookup[ Wolfram`Chatbook`Common`Private`getCloudChatbookExpressions[ ], "ACPAgentIcon" <> name ];

    (* the boxes that refer to a resource at a size (with the resource's name joined: DynamicBox holds its argument) *)
    iconResourceBoxes[ name_String, size_ ] := With[ { resource = "ACPAgentIcon" <> name },
        DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", resource ][ size ] ]
    ];

    iconTestFile[ name_String, expr_, args___ ] := Export[ FileNameJoin @ { $iconTestDirectory, name }, expr, args ];

    (* the image of an imported icon *)
    iconRaster[ KeyValuePattern[ "PNG" -> png_String ] ] := ImportByteArray[ BaseDecode @ png, "PNG" ];

    iconPixel[ icon_, pos_ ] := PixelValue[ iconRaster @ icon, pos ];

    (* whether boxes need the kernel (the window's icon is drawn by the front end alone) *)
    kernelSymbolsQ[ boxes_ ] := ! FreeQ[ boxes, s_Symbol /; StringStartsQ[ Context @ Unevaluated @ s, "Wolfram`Chatbook`" ], Infinity, Heads -> True ];

    (* configuration entries of custom agents (AgentConfig.wl's acpAgentConfigEntry) *)
    SetAttributes[ withConfigEntries, HoldRest ];
    withConfigEntries[ entries_Association, eval_ ] := Block[ { acpAgentConfigEntry },
        KeyValueMap[ (acpAgentConfigEntry[ #1 ] = #2) &, entries ];
        eval
    ];

    DirectoryQ @ $iconTestDirectory,
    True,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Front End Resources*)

(* Each built-in icon and the generic icon is a function of the size in points that gives graphics of that width, whose
   center is on the text's center (like OpenCode's logo always was) *)
VerificationTest[
    Table[
        With[ { f = iconResource @ name },
            {
                Head @ f,
                Cases[ { f[ 16 ], f[ 32 ] }, GraphicsBox[ ___, ImageSize -> size_, ___ ] :> size ],
                Cases[ f[ 16 ], (BaselinePosition -> b_) :> b, Infinity ]
            }
        ],
        { name, { "OpenCode", "Antigravity", "Claude", "Codex", "Generic" } }
    ],
    ConstantArray[ { Function, { 16, 32 }, { Center -> Center } }, 5 ],
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Resources"
]

(* The vendors' marks and the generic icon are square (16 x 16 at the window's size); OpenCode's logo keeps its 4:5
   (16 x 20, the size that the toolbar's reserve for the logo was measured with) *)
VerificationTest[
    Table[
        First @ Cases[ iconResource[ name ][ 16 ], (PlotRange -> { { x0_, x1_ }, { y0_, y1_ } }) :> Round[ (y1 - y0) / (x1 - x0), 0.01 ] ],
        { name, { "OpenCode", "Antigravity", "Claude", "Codex", "Generic" } }
    ],
    { 1.25, 1., 1., 1., 1. },
    SameTest -> Equal,
    TestID   -> "ACPAgentIcons-Resources-AspectRatio"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpAgentIcon*)

(* A built-in agent's icon is its front end resource at the given size *)
VerificationTest[
    acpAgentIcon[ #, 32 ] & /@ { "OpenCode", "Antigravity", "Claude", "Codex" },
    RawBoxes @ iconResourceBoxes[ #, 32 ] & /@ { "OpenCode", "Antigravity", "Claude", "Codex" },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-BuiltIn"
]

(* The boxes hold the resource's name as a string, which the front end looks up without the kernel (not an expression
   that joins it) *)
VerificationTest[
    { acpAgentIconBoxes[ "Claude" ], First @ acpAgentIcon[ "NoSuchAgent", 24 ] },
    {
        DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ACPAgentIconClaude" ][ 16 ] ],
        DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ACPAgentIconGeneric" ][ 24 ] ]
    },
    SameTest -> SameQ,
    TestID   -> "ACPAgentIcons-ResourceName"
]

(* A definition's "Icon" names its built-in icon; a name that isn't one of them gives the generic icon *)
VerificationTest[
    Block[
        {
            $acpAgents = <|
                $acpAgents,
                "MockACPAgent"  -> <| "Name" -> "Mock", "Icon" -> "Codex" |>,
                "MockACPAgent2" -> <| "Name" -> "Mock 2", "Icon" -> "NoSuchIcon" |>
            |>
        },
        acpAgentIcon[ #, 16 ] & /@ { "MockACPAgent", "MockACPAgent2" }
    ],
    { RawBoxes @ iconResourceBoxes[ "Codex", 16 ], RawBoxes @ iconResourceBoxes[ "Generic", 16 ] },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-DefinitionIcon"
]

(* An agent without an icon of its own gets the generic icon: an unknown ID, a custom agent without an entry or without
   an icon, and entries that aren't associations *)
VerificationTest[
    withConfigEntries[
        <|
            "Custom-aaaaaaaaaaaa" -> <| "Name" -> "A", "Icon" -> None |>,
            "Custom-bbbbbbbbbbbb" -> Missing[ "NotFound" ],
            "Custom-cccccccccccc" -> Failure[ "UnknownAgent", <| |> ]
        |>,
        acpAgentIcon[ #, 16 ] & /@ { "NoSuchAgent", "Custom-000000000000", "Custom-aaaaaaaaaaaa", "Custom-bbbbbbbbbbbb", "Custom-cccccccccccc" }
    ],
    ConstantArray[ RawBoxes @ iconResourceBoxes[ "Generic", 16 ], 5 ],
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Generic"
]

(* A custom agent's icon is the imported image as a raster at the given size, centered on the text like the built-in
   icons *)
VerificationTest[
    Module[ { icon, boxes },
        icon  = acpImportAgentIcon @ iconTestFile[ "custom.png", Image @ ConstantArray[ { 0.2, 0.4, 0.8 }, { 50, 100 } ] ];
        boxes = withConfigEntries[ <| "Custom-0123456789ab" -> <| "Name" -> "Mine", "Icon" -> icon |> |>, acpAgentIcon[ "Custom-0123456789ab", 32 ] ];
        {
            Head @ boxes,
            Cases[ boxes, GraphicsBox[ ___, ImageSize -> size_, ___ ] :> size, Infinity ],
            Cases[ boxes, (BaselinePosition -> b_) :> b, Infinity ],
            Cases[ boxes, RasterBox[ data_, ___ ] :> Dimensions @ Normal @ data, Infinity ],
            FreeQ[ boxes, _DynamicBox ]
        }
    ],
    { RawBoxes, { 32 }, { Center -> Center }, { { 64, 64, 4 } }, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Custom"
]

(* Only a PNG that decodes is shown: anything else in a (hand-edited) configuration file gives the generic icon, and
   boxes in it are never shown *)
VerificationTest[
    withConfigEntries[
        <|
            "Custom-aaaaaaaaaaaa" -> <| "Icon" -> <| "PNG" -> "not base64!" |> |>,
            "Custom-bbbbbbbbbbbb" -> <| "Icon" -> <| "PNG" -> BaseEncode @ ByteArray @ { 1, 2, 3 } |> |>,
            "Custom-cccccccccccc" -> <| "Icon" -> ButtonBox[ "x", ButtonFunction :> Print[ "clicked" ] ] |>,
            "Custom-dddddddddddd" -> <| "Icon" -> <| "Boxes" -> DynamicBox[ ToBoxes @ Print[ "evaluated" ] ] |> |>
        |>,
        acpAgentIcon[ #, 16 ] & /@ { "Custom-aaaaaaaaaaaa", "Custom-bbbbbbbbbbbb", "Custom-cccccccccccc", "Custom-dddddddddddd" }
    ],
    ConstantArray[ RawBoxes @ iconResourceBoxes[ "Generic", 16 ], 4 ],
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-CustomInvalid"
]

(* A custom icon is decoded once, whatever the size and however often it is drawn (the agent menu draws every icon each
   time the folder row is drawn); a new PNG is decoded again; acpPruneAgentIcons keeps only the given agents' icons *)
VerificationTest[
    Module[ { decoded = { }, image = Image @ ConstantArray[ { 1, 0, 0 }, { 4, 4 } ], ids = { "Custom-aaaaaaaaaaaa", "Custom-bbbbbbbbbbbb" }, kept },
        Block[
            {
                Wolfram`Chatbook`ACP`AgentIcons`Private`$customIcons  = <| |>,
                Wolfram`Chatbook`ACP`AgentIcons`Private`decodeIconPNG = (AppendTo[ decoded, # ]; image) &
            },
            withConfigEntries[
                <| First @ ids -> <| "Icon" -> <| "PNG" -> "AAAA" |> |>, Last @ ids -> <| "Icon" -> <| "PNG" -> "BBBB" |> |> |>,
                Do[ acpAgentIcon[ #, 16 ] & /@ ids; acpAgentIcon[ #, 32 ] & /@ ids; acpAgentIconBoxes /@ ids, { 3 } ]
            ];
            withConfigEntries[
                <| First @ ids -> <| "Icon" -> <| "PNG" -> "CCCC" |> |>, Last @ ids -> <| "Icon" -> <| "PNG" -> "BBBB" |> |> |>,
                Do[ acpAgentIcon[ #, 16 ] & /@ ids, { 3 } ]
            ];
            kept = Keys @ Wolfram`Chatbook`ACP`AgentIcons`Private`$customIcons;
            acpPruneAgentIcons @ { "OpenCode", Last @ ids };
            { decoded, kept, Keys @ Wolfram`Chatbook`ACP`AgentIcons`Private`$customIcons }
        ]
    ],
    { { "AAAA", "BBBB", "CCCC" }, { "Custom-aaaaaaaaaaaa", "Custom-bbbbbbbbbbbb" }, { "Custom-bbbbbbbbbbbb" } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-CustomDecodedOnce"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpAgentIconBoxes*)

(* The window keeps the icon at the window's size (16 points), which the front end draws without the kernel *)
VerificationTest[
    Module[ { icon, ids, boxes },
        icon  = acpImportAgentIcon @ iconTestFile[ "window.png", Image @ ConstantArray[ { 0.9, 0.1, 0.1 }, { 20, 20 } ] ];
        ids   = { "Claude", "Custom-0123456789ab", "NoSuchAgent" };
        boxes = withConfigEntries[ <| "Custom-0123456789ab" -> <| "Icon" -> icon |> |>, { acpAgentIconBoxes /@ ids, First @ acpAgentIcon[ #, 16 ] & /@ ids } ];
        { SameQ @@ boxes, kernelSymbolsQ /@ First @ boxes }
    ],
    { True, { False, False, False } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-WindowBoxes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpImportAgentIcon*)

(* A wide image is scaled to fit 64 x 64 pixels and centered on a transparent square: RGBA, the padding transparent,
   the image opaque and its aspect ratio kept *)
VerificationTest[
    Module[ { icon, image },
        icon  = acpImportAgentIcon @ iconTestFile[ "wide.png", Image @ ConstantArray[ { 0.2, 0.4, 0.8 }, { 50, 100 } ] ];
        image = iconRaster @ icon;
        {
            Keys @ icon,
            ImageDimensions @ image,
            ImageChannels @ image,
            Last @ iconPixel[ icon, { 1, 1 } ],
            Last @ iconPixel[ icon, { 32, 32 } ],
            Count[ ImageData[ AlphaChannel @ image ][[ All, 32 ]], a_ /; a > 0.5 ]
        }
    ],
    { { "PNG" }, { 64, 64 }, 4, 0., 1., 32 },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Import-Wide"
]

(* A small icon is scaled up (as large as the built-in icons); an image without an alpha channel (JPEG) and a
   grayscale one become RGBA, opaque *)
VerificationTest[
    {
        ImageDimensions @ iconRaster @ acpImportAgentIcon @ iconTestFile[ "small.png", Image @ ConstantArray[ { 1, 0, 0 }, { 16, 16 } ] ],
        KeyValueMap[
            Function[ { file, img },
                With[ { image = iconRaster @ acpImportAgentIcon @ iconTestFile[ file, img ] },
                    { ImageChannels @ image, Min @ ImageData @ AlphaChannel @ image }
                ]
            ],
            <|
                "photo.jpg" -> Image @ ConstantArray[ { 0.2, 0.6, 0.4 }, { 64, 64 } ],
                "gray.png"  -> Image @ ConstantArray[ 0.5, { 64, 64 } ]
            |>
        ]
    },
    { { 64, 64 }, { { 4, 1. }, { 4, 1. } } },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Import-SmallAndOpaque"
]

(* A file with several images gives its largest: an ICO with a red 16 x 16 and a blue 48 x 48 image gives blue *)
VerificationTest[
    Module[ { file },
        file = iconTestFile[ "multi.ico", { Image @ ConstantArray[ { 1, 0, 0 }, { 16, 16 } ], Image @ ConstantArray[ { 0, 0, 1 }, { 48, 48 } ] } ];
        Round @ Most @ iconPixel[ acpImportAgentIcon @ file, { 32, 32 } ]
    ],
    { 0, 0, 1 },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Import-LargestImage"
]

(* Anything that isn't one of the image formats is rejected without being imported: a package (whose importer would
   evaluate it), text named as a PNG, a folder, a missing file *)
VerificationTest[
    Module[ { files },
        Clear[ Wolfram`ChatbookTests`ACPAgentIcons`$evaluated ];
        files = {
            iconTestFile[ "icon.wl", "Wolfram`ChatbookTests`ACPAgentIcons`$evaluated = True;", "Text" ],
            iconTestFile[ "text.png", "Wolfram`ChatbookTests`ACPAgentIcons`$evaluated = True;", "Text" ],
            $iconTestDirectory,
            FileNameJoin @ { $iconTestDirectory, "missing.png" }
        };
        {
            MatchQ[ acpImportAgentIcon /@ files, { Failure[ "NotAnImage", KeyValuePattern[ "File" -> _String ] ].. } ],
            ValueQ @ Wolfram`ChatbookTests`ACPAgentIcons`$evaluated
        }
    ],
    { True, False },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Import-NotAnImage"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Template*)

(* ACPChat.nb's "ACPAgentIcon" shows the boxes in the window's TaggingRules, else (a window made before the icon was
   stored) OpenCode's logo; the front end evaluates it, never the kernel *)
VerificationTest[
    Module[ { display },
        display = FirstCase[
            Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Wolfram", "ACPChat.nb" }, "NB" ],
            Cell[ StyleData[ "ACPAgentIcon", ___ ], ___, TemplateBoxOptions -> KeyValuePattern[ DisplayFunction -> f_ ], ___ ] :> f,
            Missing[ ],
            Infinity
        ];
        {
            Count[ display, HoldPattern @ CurrentValue[ _, { TaggingRules, "ACP", "AgentIcon" } ], Infinity ] > 0,
            ! FreeQ[ display, HoldPattern[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ACPAgentIconOpenCode" ][ 16 ] ] ],
            Cases[ display, DynamicBox[ __, Evaluator -> e_, ___ ] :> e, Infinity ],
            kernelSymbolsQ @ display
        }
    ],
    { True, True, { None }, False },
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Template"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    Quiet @ DeleteDirectory[ $iconTestDirectory, DeleteContents -> True ];
    acpPruneAgentIcons @ { }; (* the icons that the tests decoded *)
    DirectoryQ @ $iconTestDirectory,
    False,
    SameTest -> MatchQ,
    TestID   -> "ACPAgentIcons-Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)
