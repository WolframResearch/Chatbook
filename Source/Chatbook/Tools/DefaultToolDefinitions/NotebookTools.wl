(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Tools`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"                     ];
Needs[ "Wolfram`Chatbook`Common`"              ];
Needs[ "Wolfram`Chatbook`Tools`NotebookTools`" ];

(* The tools are implemented in their own context (Tools/NotebookTools.wl): *)
$ChatbookContexts = Union[ $ChatbookContexts, { "Wolfram`Chatbook`Tools`NotebookTools`" } ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)

(* The commands of the Simple tool method: none of them starts with the command of another tool *)
$notebookToolShortNames = <|
    "ListNotebooks"  -> "nb_list",
    "OpenNotebook"   -> "nb_open",
    "GetOutline"     -> "nb_outline",
    "ReadCells"      -> "nb_cells",
    "SearchNotebook" -> "nb_find",
    "EditInCell"     -> "nb_edit",
    "WriteCells"     -> "nb_write",
    "CloseNotebook"  -> "nb_close"
|>;

(* The machine names that differ from toolDefaultData's: toMachineToolName gives "edit_incell" for EditInCell, whose
   canonical name "EditIncell" is not its key, so getToolByName would not find it *)
$notebookToolNames = <| "EditInCell" -> "edit_in_cell" |>;

(* Where the labels of the tools' calls come from (see Tools/ToolCallLabels.wl). What a search or an edit is for says
   more than a default label, so the model writes those. The others name the notebook that they work on: *)
$notebookToolLabelFunctions = <|
    "SearchNotebook" -> Automatic,
    "EditInCell"     -> Automatic,
    "WriteCells"     -> Automatic,
    "OpenNotebook"   -> notebookToolCallLabels[ "OpenNotebook" ],
    "GetOutline"     -> notebookToolCallLabels[ "GetOutline" ],
    "ReadCells"      -> notebookToolCallLabels[ "ReadCells" ],
    "CloseNotebook"  -> notebookToolCallLabels[ "CloseNotebook" ]
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Specs*)

(* The notebook editing tools ($notebookToolSpecs: ListNotebooks, OpenNotebook, GetOutline, ReadCells, SearchNotebook,
   EditInCell, WriteCells, CloseNotebook). They edit the user's notebooks, so they are only enabled in the
   sidebar and the Notebook Assistant window, on 16.0+ with a front end that makes snapshots (the cheap checks
   first). *)
KeyValueMap[
    Function[ { name, spec },
        $defaultChatTools0[ name ] = <|
            toolDefaultData[ name ],
            "Name"               -> Lookup[ $notebookToolNames, name, toMachineToolName @ name ],
            "ShortName"          -> $notebookToolShortNames[ name ],
            (* TODO: give these tools their own icons instead of reusing the ones from CreateNotebook *)
            "Icon"               -> $createNotebookIcon,
            "CallIcon"           -> toolCallIconResource[ "CreateNotebook" ],
            "Enabled"            :> TrueQ[ $WorkspaceChat || $SidebarChat ] && notebookToolsSupportedQ[ ],
            "FormattingFunction" -> toolAutoFormatter,
            "Hidden"             -> True,
            "Origin"             -> "BuiltIn",
            "LabelFunction"      -> Lookup[ $notebookToolLabelFunctions, name, None ],
            spec
        |>
    ],
    $notebookToolSpecs
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
