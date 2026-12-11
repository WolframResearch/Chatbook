(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ACP`AgentIcons`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ACP`Common`" ];

(* The agents' icons (see docs/acp-window.md, "The agent's icon"):
   - a built-in agent's icon is the front end resource "ACPAgentIcon" <> name (Developer/Resources/FrontEndResources/ACP:
     the vendors' marks, unmodified), a function of the size in points, which the front end applies;
   - a custom agent's icon is the image that the user chose, which acpImportAgentIcon sanitized (a 64 x 64 PNG in the
     agent's configuration entry), drawn as a raster: only the kernel's image boxes are ever shown, never boxes from
     the configuration file. Each icon is decoded once ($customIcons);
   - every other agent gets "ACPAgentIconGeneric".
   The window's icon (ACPChat.nb's "ACPAgentIcon" template, on the agent's messages and in the toolbar) is the boxes of
   acpAgentIconBoxes, which the window keeps in its TaggingRules ({"ACP", "AgentIcon"}). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$builtInAgentIcons = { "OpenCode", "Antigravity", "Claude", "Codex" };

(* The size in points of the window's icon (the template's), like OpenCode's logo at its smallest size: *)
$windowIconSize = 16;

(* The pixels of a custom icon (acpImportAgentIcon): four per point of the window's icon *)
$customIconPixels = 64;

(* The formats that acpImportAgentIcon imports (raster images only): *)
$iconImageFormats = { "PNG", "JPEG", "GIF", "BMP", "TIFF", "WebP", "ICO" };

(* The decoded icons of custom agents (decoding takes about 30 ms, and the toolbar's agent menu draws every icon each
   time the folder row is drawn): <| id -> { png, image or None } |>, at most one entry per custom agent. A new PNG is
   decoded again; acpPruneAgentIcons drops the entries of removed agents when the configuration is written. *)
If[ ! AssociationQ @ $customIcons, $customIcons = <| |> ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpAgentIcon*)

(* The icon of an agent at a size in points, for menus and the Agents window: RawBoxes, so that it can be used in a
   Grid, Row or button label. *)
acpAgentIcon // beginDefinition;
acpAgentIcon[ id_String, size_? Positive ] := RawBoxes @ agentIconBoxes[ id, size ];
acpAgentIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpAgentIconBoxes*)

(* The boxes of an agent's icon at the window's size, which the window keeps in its TaggingRules ({"ACP", "AgentIcon"})
   for ACPChat.nb's "ACPAgentIcon" template *)
acpAgentIconBoxes // beginDefinition;
acpAgentIconBoxes[ id_String ] := agentIconBoxes[ id, $windowIconSize ];
acpAgentIconBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentIconBoxes*)
agentIconBoxes // beginDefinition;

agentIconBoxes[ id_String, size_ ] := Replace[
    builtInIconName @ id,
    {
        name_String :> resourceIconBoxes[ name, size ],
        None        :> Replace[ customIconImage @ id, {
            image_? ImageQ :> rasterIconBoxes[ image, size ],
            None           :> resourceIconBoxes[ "Generic", size ]
        } ]
    }
];

agentIconBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*builtInIconName*)

(* The definition's "Icon", else the ID of a built-in agent (for definitions without one) *)
builtInIconName // beginDefinition;

builtInIconName[ id_String ] := Replace[
    $acpAgents @ id,
    {
        KeyValuePattern[ "Icon" -> name_String ] /; MemberQ[ $builtInAgentIcons, name ] :> name,
        _ :> If[ MemberQ[ $builtInAgentIcons, id ], id, None ]
    }
];

builtInIconName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*customIconImage*)

(* The image of a custom agent's configuration entry (<| "Icon" -> <| "PNG" -> base64 |> |>), or None (also for an
   entry that isn't there or whose PNG doesn't decode, e.g. an edited configuration file) *)
customIconImage // beginDefinition;

customIconImage[ id_String ] := Replace[
    acpAgentConfigEntry @ id,
    {
        KeyValuePattern[ "Icon" -> KeyValuePattern[ "PNG" -> png_String ] ] :> cachedIconImage[ id, png ],
        _ :> None
    }
];

customIconImage // endDefinition;


cachedIconImage // beginDefinition;

cachedIconImage[ id_String, png_String ] := With[ { cached = Lookup[ $customIcons, id, None ] },
    If[ ListQ @ cached && First @ cached === png,
        Last @ cached,
        Last[ $customIcons[ id ] = { png, decodeIconPNG @ png } ]
    ]
];

cachedIconImage // endDefinition;


decodeIconPNG // beginDefinition;

decodeIconPNG[ png_String ] := Quiet @ Replace[
    BaseDecode @ png,
    {
        bytes_ByteArray :> Replace[ ImportByteArray[ bytes, "PNG" ], Except[ _? ImageQ ] -> None ],
        _               :> None
    }
];

decodeIconPNG // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resourceIconBoxes*)

(* The front end looks up and applies the resource (no kernel needed): the boxes hold the resource's name as a string
   (DynamicBox holds its argument, so the name is joined first) *)
resourceIconBoxes // beginDefinition;

resourceIconBoxes[ name_String, size_ ] := With[ { resource = "ACPAgentIcon" <> name },
    DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", resource ][ size ] ]
];

resourceIconBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*rasterIconBoxes*)

(* The baseline like the built-in icons' *)
rasterIconBoxes // beginDefinition;
rasterIconBoxes[ image_? ImageQ, size_ ] := ToBoxes @ Image[ image, ImageSize -> size, BaselinePosition -> (Center -> Center) ];
rasterIconBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpPruneAgentIcons*)

(* Keeps the decoded icons of the given agents only (AgentConfig.wl, when it writes the configuration) *)
acpPruneAgentIcons // beginDefinition;
acpPruneAgentIcons[ ids_List ] := ($customIcons = KeyTake[ $customIcons, ids ]; Null);
acpPruneAgentIcons // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpImportAgentIcon*)

(* The icon of a custom agent from an image file that the user chose: <| "PNG" -> base64 |> (the image scaled to fit
   64 x 64 pixels, centered on a transparent square, as an 8-bit RGBA PNG), or Failure["NotAnImage", ...] for a file
   that isn't one of the image formats or doesn't import as an image. *)
acpImportAgentIcon // beginDefinition;

acpImportAgentIcon[ file_String ] := Replace[
    importIconImage @ file,
    {
        image_? ImageQ :> <| "PNG" -> BaseEncode @ ExportByteArray[ fitIcon @ image, "PNG" ] |>,
        None           :> Failure[ "NotAnImage", <| "File" -> file |> ]
    }
];

acpImportAgentIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*importIconImage*)

(* Only image formats are imported, with the format named, so that no other importer runs on the chosen file (e.g. the
   one for packages, which evaluates the file). A file with several images (an ICO's sizes, a GIF's frames) gives its
   largest. A huge image takes the kernel as long as Import does; the user chose it. *)
importIconImage // beginDefinition;

importIconImage[ file_String ] := Module[ { format, images },
    format = Quiet @ FileFormat @ file;
    images = If[ MemberQ[ $iconImageFormats, format ], Select[ Flatten @ { Quiet @ Import[ file, format ] }, ImageQ ], { } ];
    If[ images === { }, None, First @ MaximalBy[ images, Times @@ ImageDimensions[ # ] & ] ]
];

importIconImage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*fitIcon*)

(* Scaled up or down to fit the square, so that a custom icon is as large as the built-in icons (and as sharp as they
   are where it can be), in RGB with an alpha channel whatever the file's color space *)
fitIcon // beginDefinition;

fitIcon[ image_? ImageQ ] := Module[ { rgb },
    rgb = ColorConvert[ ImageResize[ image, { { $customIconPixels }, { $customIconPixels } } ], "RGB" ];
    Image[
        ImageCrop[
            If[ ImageChannels @ rgb === 4, rgb, SetAlphaChannel @ rgb ],
            { $customIconPixels, $customIconPixels },
            Padding -> Transparent
        ],
        "Byte"
    ]
];

fitIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
