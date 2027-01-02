(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ChatModes`Context`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"                  ];
Needs[ "Wolfram`Chatbook`Common`"           ];
Needs[ "Wolfram`Chatbook`ChatModes`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$maxCellsBeforeSelection    = 100;
$maxCellsAfterSelection     = 50;
$notebookInstructionsPrompt = True;
$currentSelectionIndicator  = { $leftSelectionIndicator, $rightSelectionIndicator };
$notebookContextLimitScale  = 0.25;
$downScaledSettings         = { "MaxCellStringLength", "MaxContextTokens", "MaxOutputCellStringLength" };
(* The notebook context and NotebookReader pages are limited as if MaxContextTokens was at most this, so that they don't
   grow with larger chat budgets (e.g. the Notebook Assistant's): *)
$maxNotebookContextTokens   = 2^15;
$maxContextImages           = 5;
$contextPrompt              = None;
$selectionPrompt            = None;
$contextImages              = { };
$sidebarSelectionContext    = None;
$includeRelativeTimes       = True;
$notebookReaderPageSize     = 50;

$notebookContextTemplate = StringTemplate[ "\
IMPORTANT: Below is some metadata and content from the user's currently selected notebook. \
The location of the user's current selection is marked by %%SelectionIndicator%%. \
Use this to determine where the user is in the notebook.

<notebook>
<metadata>%%NotebookMetadata%%</metadata>
<content>
%%NotebookContent%%
</content>
</notebook>", Delimiters -> "%%" ];

$$exclusionReason  = None | { __String };
$$exclusionReasons = { $$exclusionReason... };

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ToggleChatInclusion*)
ToggleChatInclusion // beginDefinition;

ToggleChatInclusion[ ] :=
    catchMine @ ToggleChatInclusion @ InputNotebook[ ];

ToggleChatInclusion[ obj: _CellObject|_NotebookObject ] := catchMine @ Enclose[
    ToggleChatInclusion[ obj, ! ConfirmMatch[ currentlyIncludedQ @ obj, True|False, "Included" ] ],
    throwInternalFailure
];

ToggleChatInclusion[ obj: _CellObject|_NotebookObject, True ] := catchMine @ Enclose[
    ConfirmMatch[ includeInChatHistory @ obj, True, "Include" ],
    throwInternalFailure
];

ToggleChatInclusion[ obj: _CellObject|_NotebookObject, False ] := catchMine @ Enclose[
    ConfirmMatch[ excludeFromChatHistory @ obj, False, "Exclude" ],
    throwInternalFailure
];

ToggleChatInclusion // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*currentlyIncludedQ*)
currentlyIncludedQ // beginDefinition;
currentlyIncludedQ[ obj_ ] := currentlyIncludedQ[ obj, CurrentChatSettings[ obj, "ExcludeFromChat" ] ];
currentlyIncludedQ[ obj_, True ] := False;
currentlyIncludedQ[ obj_, False|$$unspecified ] := True;
currentlyIncludedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*includeInChatHistory*)
includeInChatHistory // beginDefinition;
includeInChatHistory[ obj_ ] := (CurrentChatSettings[ obj, "ExcludeFromChat" ] = Inherited; currentlyIncludedQ @ obj);
includeInChatHistory // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*excludeFromChatHistory*)
excludeFromChatHistory // beginDefinition;
excludeFromChatHistory[ obj_ ] := (CurrentChatSettings[ obj, "ExcludeFromChat" ] = True; currentlyIncludedQ @ obj);
excludeFromChatHistory // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SourceNotebookObjectInformation*)
SourceNotebookObjectInformation // beginDefinition;

SourceNotebookObjectInformation[ ] := catchMine @ Enclose[
    Select[
        ConfirmMatch[ sourceNotebookInformation[ ], { ___Association }, "NotebookInformation" ],
        #[ "Usable" ] &
    ],
    throwInternalFailure
];

SourceNotebookObjectInformation // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sourceNotebookInformation*)
sourceNotebookInformation // beginDefinition;

sourceNotebookInformation[ ] := Enclose[
    Catch @ Module[ { info, reasons, usable, included, index, transposed },

        info = ConfirmMatch[ DeleteMissing @ notebookInformation @ All, { ___Association }, "NotebookInformation" ];
        reasons = ConfirmMatch[ exclusionReason /@ info, $$exclusionReasons, "Reasons" ];

        usable   = Thread[ "Usable"   -> MatchQ[ None | { "Excluded" } ] /@ reasons ];
        included = Thread[ "Included" -> SameAs[ None ] /@ reasons ];
        index    = Thread[ "Index"    -> Range @ Length @ info ];

        transposed = ConfirmBy[
            Transpose @ { info, Thread[ "ExclusionReasons" -> reasons ], usable, included, index },
            ListQ,
            "Transposed"
        ];

        Association /@ transposed
    ],
    throwInternalFailure
];

sourceNotebookInformation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*exclusionReason*)
exclusionReason // beginDefinition;

exclusionReason[ info_Association ] := Enclose[
    Module[ { tested, keys },
        tested = ConfirmBy[ Comap[ $exclusionTests, info ], AssociationQ, "Tested" ];
        keys = ConfirmMatch[ Keys @ Select[ tested, TrueQ ], { ___String }, "Keys" ];
        Replace[ keys, { } -> None ]
    ],
    throwInternalFailure
];

exclusionReason // endDefinition;


$exclusionTests = <|
    "Excluded"      -> Function[ #[ "ChatNotebookSettings", "ExcludeFromChat" ] === True ],
    "Invisible"     -> Function[ #[ "Visible" ] === False ],
    "WindowFrame"   -> Function[ MatchQ[ #[ "WindowFrame" ], Except[ "Normal" ] ] ],
    "WorkspaceChat" -> Function[ #[ "ChatNotebookSettings", "WorkspaceChat" ] ]
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*includedNotebookQ*)
includedNotebookQ // beginDefinition;

(* Gives True if nbo would be "Included" in SourceNotebookObjectInformation[ ], without getting info for other
   notebooks: *)
includedNotebookQ[ nbo_NotebookObject ] :=
    MatchQ[ notebookInformation @ { nbo }, { info_Association /; exclusionReason @ info === None } ];

includedNotebookQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resolveFocusedNotebook*)
resolveFocusedNotebook // beginDefinition;

resolveFocusedNotebook[ focused_ ] :=
    Module[ { info },
        If[ notebookObjectQ @ focused,
            info = notebookInformation @ focused;
            If[ MatchQ[ info, _Association ] && exclusionReason @ info === None,
                Return @ { focused, info }
            ]
        ];
        getUserNotebookInformation[ ]
    ];

resolveFocusedNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*contextNotebook*)
(* Gives { notebook, info } for the user's notebook that notebook context is taken from: the focused notebook in
   workspace chats, otherwise the notebook that contains the chat (e.g. the notebook with the sidebar): *)
contextNotebook // beginDefinition;
contextNotebook[ settings_Association ] /; TrueQ @ $WorkspaceChat := resolveFocusedNotebook @ settings[ "FocusedNotebook" ];
contextNotebook[ settings_Association ] := { $evaluationNotebook, Automatic };
contextNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Context from other notebooks*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getSidebarPrompt*)
getSidebarPrompt // beginDefinition;

getSidebarPrompt[ settings_Association ] :=
    If[ TrueQ @ $SidebarChat && TrueQ @ settings[ "AllowSelectionContext" ],
        getContextFromSelection[ $evaluationNotebook, settings ] // LogChatTiming[ "GetWorkspacePrompt" ],
        None
    ];

getSidebarPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getWorkspacePrompt*)
getWorkspacePrompt // beginDefinition;

getWorkspacePrompt[ settings_Association ] :=
    If[ TrueQ @ $WorkspaceChat && TrueQ @ settings[ "AllowSelectionContext" ],
        getContextFromSelection[ $evaluationNotebook, settings ] // LogChatTiming[ "GetWorkspacePrompt" ],
        None
    ];

getWorkspacePrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getContextFromSelection*)
getContextFromSelection // beginDefinition;
getContextFromSelection // Options = {
    "NotebookInstructionsPrompt" -> True,
    "MaxCellsBeforeSelection"    :> $maxCellsBeforeSelection,
    "MaxCellsAfterSelection"     :> $maxCellsAfterSelection
};

getContextFromSelection[ chatNB_NotebookObject, settings_Association, opts: OptionsPattern[ ] ] :=
    Module[ { userNotebook, info },
        { userNotebook, info } = contextNotebook @ settings;
        getContextFromSelection[ chatNB, userNotebook, info, settings, opts ]
    ];

getContextFromSelection[ _NotebookObject, None, _Association, OptionsPattern[ ] ] :=
    None;

getContextFromSelection[ chatNB_, nbo_NotebookObject, settings_Association, opts: OptionsPattern[ ] ] :=
    getContextFromSelection[ chatNB, nbo, Automatic, settings, opts ];

getContextFromSelection[ _, None, _, _Association, OptionsPattern[ ] ] :=
    None;

getContextFromSelection[
    _,
    nbo_NotebookObject,
    info: (Automatic | _Association),
    settings0_Association,
    OptionsPattern[ ]
] := Enclose[
    Catch @ Block[
        {
            $notebookInstructionsPrompt = OptionValue[ "NotebookInstructionsPrompt" ],
            $maxCellsBeforeSelection    = OptionValue[ "MaxCellsBeforeSelection"    ],
            $maxCellsAfterSelection     = OptionValue[ "MaxCellsAfterSelection"     ],
            $notebookMetadataString     = getNotebookMetadataString[ nbo, info ]
        },
        Module[ { settings, selectionData },
            settings = ConfirmBy[ downScaledSettings @ settings0, AssociationQ, "Settings" ];

            selectionData = ConfirmMatch[
                LogChatTiming @ selectContextCells @ nbo,
                _Association|None,
                "SelectionData"
            ];

            If[ selectionData === None, Throw @ None ];

            ConfirmBy[
                withContextCellSyntax[
                    nbo,
                    withNotebookContextBudget @ getContextFromSelection0[ addSectionCells[ nbo, selectionData ], settings ]
                ],
                StringQ,
                "Context"
            ]
        ]
    ],
    throwInternalFailure
];

getContextFromSelection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withContextCellSyntax*)
(* Evaluates eval, which serializes cells of the user's notebook nbo for the chat. If the chat has the notebook tools,
   the cells are in the cell syntax (docs/cell-syntax.md) with the ids of those tools, so that a cell reads the same
   and has the same id in the notebook context, in NotebookReader results and in the tools, and can be edited without
   reading it again. Otherwise they are the markdown that they always were.
   This must not be nested: an inner call would lose what the outer one records for the tools. *)
withContextCellSyntax // beginDefinition;
withContextCellSyntax // Attributes = { HoldRest };

withContextCellSyntax[ nbo_NotebookObject, eval_ ] :=
    If[ notebookToolsSelectedQ[ ],
        withNotebookCellSyntax[ nbo, addCellsNotShown[ nbo, eval ] ],
        Block[ { $includeCellXML = False }, eval ]
    ];

withContextCellSyntax // endDefinition;


(* A notebook context in the cell syntax with a last line that names the cells of the notebook that it does not show,
   as the ranges that the ReadCells tool takes, so that the model knows that there is more. A page of NotebookReader
   says itself where it ends and is left as it is. This costs one Cells call. The cells are not checked for being
   excluded from chats, which is a front end call for each of them: the line says that such cells stay hidden, and
   ReadCells leaves them out. *)
addCellsNotShown // beginDefinition;

addCellsNotShown[ nbo_NotebookObject, context_String ] :=
    Module[ { shown, ids, runs },
        shown = StringCases[ context, StartOfLine ~~ "<cell id='" ~~ id: Except[ "'" ].. ~~ "'" :> id ];
        ids   = DeleteDuplicates[ $cellIDFunction /@ Cells @ nbo ]; (* the cells of a section have the same id *)
        (* runs of cells that follow each other in the notebook: *)
        runs  = Cases[ Split[ { #, MemberQ[ shown, # ] } & /@ ids, Last @ #1 === Last @ #2 & ], { { _, False }, ___ } ][[ All, All, 1 ]];
        If[ runs === { },
            context,
            StringJoin[
                context,
                "\n\n[Not shown: the cells ",
                StringRiffle[ If[ Length @ # === 1, First @ #, First @ # <> "-" <> Last @ # ] & /@ runs, ", " ],
                " of the notebook. ReadCells reads them, but not cells that the user excluded from AI chats: those stay hidden.]"
            ]
        ]
    ];

addCellsNotShown[ _, other_ ] := other;

addCellsNotShown // endDefinition;


(* In a structured notebook, the sections that are one block (see docs/cell-syntax.md) are always shown, and all of each,
   however far they are from the selection: they are short, and a block must not leave out an item that is there. The
   limits on the number of cells count the other cells. *)
addSectionCells // beginDefinition;

addSectionCells[ nbo_NotebookObject, data_Association ] /; AssociationQ @ $structuredNotebook :=
    Module[ { shown, sections, first, rest, more },
        shown    = Join @@ Lookup[ data, { "Before", "Selected", "After" } ];
        sections = sectionCells @ nbo;
        { first, rest } = TakeDrop[ #, LengthWhile[ #, ! MemberQ[ shown, # ] & ] ] & @ Cells @ nbo;
        rest = Reverse @ TakeWhile[ Reverse @ rest, ! MemberQ[ shown, # ] & ];
        (* of cells that are not shown, the ones to show too, in place of the shown cells of sections: *)
        more[ cells_, instead_ ] := With[ { others = DeleteCases[ cells, Alternatives @@ sections ] },
            includedCellObjects @ DeleteCases[ cells, Alternatives @@ Drop[ others, UpTo @ Length @ Intersection[ instead, sections ] ] ]
        ];
        <|
            "Before"   -> Join[ Reverse @ more[ Reverse @ first, data[ "Before" ] ], data[ "Before" ] ],
            "Selected" -> data[ "Selected" ],
            "After"    -> Join[ data[ "After" ], more[ rest, data[ "After" ] ] ]
        |>
    ];

addSectionCells[ _, data_ ] := data;

addSectionCells // endDefinition;


getContextFromSelection0 // beginDefinition;

(* With one selected cell, the context is built with the selection information of that cell. getSelectionInfo gives
   None or an association, so the call in the Block uses the next definition. That call must stay without a condition:
   for this left side, the 16.0 kernel evaluates a condition on the right side twice, and in a Block the body with it,
   so the whole context would be built twice. *)
getContextFromSelection0[ selectionData: KeyValuePattern[ "Selected" -> { cell_CellObject } ], settings_ ] /;
    ! MatchQ[ $selectionInfo, None|_Association ] :=
        Block[ { $selectionInfo = getSelectionInfo @ cell },
            getContextFromSelection0[ selectionData, settings ]
        ];

getContextFromSelection0[ selectionData_Association, settings0_ ] := Enclose[
    Catch @ Module[
        {
            images, settings, cellObjects, cells, len1, len2, before, selected, after, marked, messages, string,
            nbCtx
        },

        images   = contextImagesAllowedQ @ settings0;
        settings = <| settings0, "Multimodal" -> images |>;

        cellObjects = ConfirmMatch[ Flatten @ Values @ selectionData, { ___CellObject }, "CellObjects" ];
        cells = ConfirmMatch[ LogChatTiming @ notebookRead @ cellObjects, { ___Cell }, "Cells" ];

        len1 = Length @ ConfirmMatch[ selectionData[ "Before"   ], { ___CellObject }, "BeforeLength"   ];
        len2 = Length @ ConfirmMatch[ selectionData[ "Selected" ], { ___CellObject }, "SelectedLength" ];

        before   = ConfirmMatch[ cells[[ 1 ;; len1 ]]              , { ___Cell }, "BeforeCells"   ];
        selected = ConfirmMatch[ cells[[ len1 + 1 ;; len1 + len2 ]], { ___Cell }, "SelectedCells" ];
        after    = ConfirmMatch[ cells[[ len1 + len2 + 1 ;; All ]] , { ___Cell }, "AfterCells"    ];

        { before, selected, after } = foldSections[ DeleteCases[ #, _? chatExcludedQ ] & /@ { before, selected, after } ];

        marked = ConfirmMatch[ insertSelectionIndicator @ { before, selected, after }, { ___Cell }, "Marked" ];
        messages = ConfirmMatch[
            Block[ { $multimodalMessages = images, $countImageTokens = images },
                LogChatTiming @ makeChatMessages[ settings, marked, False ]
            ],
            { ___Association },
            "Messages"
        ];

        string = ConfirmBy[ messagesToString[ messages, "MessageTemplate" -> None ], StringQ, "String" ];

        $contextImages = ConfirmMatch[
            If[ images, selectContextImages[ messages, string ], { } ],
            { ___List },
            "ContextImages"
        ];

        $contextPrompt   = processContextPromptString @ string;
        $selectionPrompt = extractSelectionPrompt @ string;

        $lastContextPrompt   = $contextPrompt;
        $lastSelectionPrompt = $selectionPrompt;

        nbCtx = ConfirmBy[ applyNotebookContextTemplate @ string, StringQ, "NotebookContext" ];

        (* FIXME: pass $selectionPrompt instead of extracting again: *)
        nbCtx = postProcessNotebookContextString[ nbCtx, string ];

        (* Cell tags keep the cells apart, so there are no code blocks of adjacent cells to merge, and a body is left
           as the tools read it: *)
        If[ TrueQ @ $includeCellXML, nbCtx, ConfirmBy[ mergeCodeBlocks @ nbCtx, StringQ, "Merged" ] ]
    ],
    throwInternalFailure
];

getContextFromSelection0 // endDefinition;


(* The cells before, in and after the selection, with one cell for each section of a structured notebook that is a block.
   It is selected if one of the cells of the section is. The heading that ends a section can be one of the cells that are
   not shown, so its items are the cells that have its name as their id, if the tools have named them (sectionCells). *)
foldSections // beginDefinition;

foldSections[ cells: { _List, _List, _List } ] /; AssociationQ @ $structuredNotebook && cells =!= { { }, { }, { } } :=
    Module[ { all, ids, folded },
        all    = Catenate @ MapThread[ Thread[ { #1, #2 } ] &, { cells, Range @ 3 } ];
        ids    = $cellIDFunction /@ all[[ All, 1 ]];
        folded = joinSections[
            all,
            Function[ section,
                With[ { named = Select[ Cases[ Flatten @ { section[ "Header" ], section[ "Cells" ] }, _Integer ], ids[[ # ]] === section[ "ID" ] & ] },
                    If[ named === { }, section, <| section, "Cells" -> DeleteCases[ named, section[ "Header" ] ] |> ]
                ]
            ] /@ structuredSections @@ Transpose[ cellStyleAndTags /@ all[[ All, 1 ]] ],
            Function[ { section, header, items },
                With[ { places = Last /@ DeleteCases[ Prepend[ items, header ], None ] },
                    { Cell @ Verbatim @ sectionString[ section, First /@ items, False ], If[ MemberQ[ places, 2 ], 2, First @ places ] }
                ]
            ]
        ];
        Cases[ folded, { cell_, # } :> cell ] & /@ Range @ 3
    ];

foldSections[ cells_ ] := cells;

foldSections // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*contextImagesAllowedQ*)
contextImagesAllowedQ // beginDefinition;

contextImagesAllowedQ[ settings_Association ] :=
    TrueQ @ settings[ "Multimodal" ] && contextImagesAllowedQ @ allowedMultimodalRoles @ settings;

contextImagesAllowedQ[ All ] := True;
contextImagesAllowedQ[ roles_List ] := MemberQ[ roles, "User" ];
contextImagesAllowedQ[ _ ] := False;

contextImagesAllowedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*contextImageParts*)
contextImageParts // beginDefinition;

contextImageParts[ messages_List ] := DeleteDuplicatesBy[
    Flatten[ contextImageParts /@ messages, 1 ],
    Replace[ #, { { link_String, _ } :> link, { None, img_ } :> img } ] &
];

contextImageParts[ KeyValuePattern[ "Content" -> content_List ] ] := SequenceCases[
    content,
    { text: Repeated[ $$contextTextPart, { 0, 1 } ], img: KeyValuePattern[ "Type" -> "Image" ] } :>
        { imageLink @ text, img }
];

contextImageParts[ _ ] :=
    { };

contextImageParts // endDefinition;

$$contextTextPart = _String | KeyValuePattern @ { "Type" -> "Text", "Data" -> _String };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*selectContextImages*)
selectContextImages // beginDefinition;

selectContextImages[ messages_List, context_String ] :=
    Module[ { parts, selection, links, positions, indexed },
        parts = contextImageParts @ messages;
        If[ Length @ parts <= $maxContextImages, Return @ parts ];

        selection = First[
            StringPosition[
                context,
                Shortest[ $leftSelectionIndicator ~~ ___ ~~ $rightSelectionIndicator ],
                1
            ],
            Missing[ "NotFound" ]
        ];
        If[ MissingQ @ selection, Return @ Take[ parts, $maxContextImages ] ];

        links = DeleteDuplicates @ Cases[ parts, { link_String, _ } :> link ];
        positions = If[ links === { },
            <| |>,
            GroupBy[ StringPosition[ context, Alternatives @@ links ], StringTake[ context, # ] & ]
        ];
        indexed = MapIndexed[
            { #1, First @ #2, contextImageDistance[ #1, selection, positions ] } &,
            parts
        ];
        First /@ Take[ SortBy[ indexed, { Last, #[[ 2 ]] & } ], $maxContextImages ]
    ];

selectContextImages // endDefinition;


contextImageDistance // beginDefinition;

contextImageDistance[ { link_String, _ }, selection_, positions_Association ] :=
    With[ { found = Lookup[ positions, link, { } ] },
        If[ found === { }, Infinity, Min[ intervalDistance[ #, selection ] & /@ found ] ]
    ];

contextImageDistance[ _, _, _Association ] :=
    Infinity;

contextImageDistance // endDefinition;


intervalDistance // beginDefinition;
intervalDistance[ { a1_Integer, a2_Integer }, { b1_Integer, b2_Integer } ] :=
    Max[ 0, Max[ a1, b1 ] - Min[ a2, b2 ] - 1 ];
intervalDistance // endDefinition;


imageLink // beginDefinition;

imageLink[ ] := None;

imageLink[ KeyValuePattern[ "Data" -> text_String ] ] := imageLink @ text;

imageLink[ text_String ] := Last[
    StringCases[ text, Shortest[ "![" ~~ Except[ "\n" ]... ~~ "](" ~~ Except[ ")" | "\n" ].. ~~ ")" ] ],
    None
];

imageLink // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getNotebookMetadataString*)
getNotebookMetadataString // beginDefinition;

getNotebookMetadataString[ nbo_NotebookObject ] :=
    getNotebookMetadataString[ nbo, Automatic ];

getNotebookMetadataString[ nbo_NotebookObject, Automatic ] :=
    getNotebookMetadataString[ nbo, notebookInformation @ nbo ];

getNotebookMetadataString[ _NotebookObject, info_Association ] := Enclose[
    ConfirmBy[ getNotebookMetadataString0 @ info, StringQ, "Metadata" ],
    throwInternalFailure
];

getNotebookMetadataString // endDefinition;


getNotebookMetadataString0 // beginDefinition;

getNotebookMetadataString0[ info_Association ] := Enclose[
    Module[ { modified, date, dateString, modificationInfo, nbo, nboString, resourceType },

        modified = TrueQ @ info[ "ModifiedInMemory" ];
        date     = info[ "MemoryModificationTime" ];

        (* Relative times are left out where they would go stale, e.g. in NotebookReader tool results: *)
        dateString = If[ modified && DateObjectQ @ date,
                         ConfirmBy[
                             If[ TrueQ @ $includeRelativeTimes,
                                 DateString @ date <> " (" <> relativeTimeString @ date <> ")",
                                 DateString @ date
                             ],
                             StringQ,
                             "Date"
                         ],
                         Missing[ ]
                     ];

        modificationInfo = DeleteMissing @ <| "ModifiedInMemory" -> modified, "MemoryModificationTime" -> dateString |>;

        nbo = ConfirmMatch[ info[ "NotebookObject" ], _NotebookObject, "NotebookObject" ];

        nboString = ToString[ nbo, InputForm ] <> " (Use this to reference the user's notebook in the evaluator tool)";

        resourceType = Replace[ info[ "ResourceType" ], type_String :> type <> " (a resource definition notebook)" ];

        StringRiffle[
            KeyValueMap[
                ToString[ #1 ] <> ": " <> ToString[ #2 ] &,
                Association[
                    "NotebookObject" -> nboString,
                    KeyTake[ info, { "WindowTitle", "FileName" } ],
                    If[ StringQ @ resourceType, "ResourceType" -> resourceType, Nothing ],
                    modificationInfo
                ]
            ],
            "\n"
        ]
    ],
    throwInternalFailure
];

getNotebookMetadataString0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*downScaledSettings*)
downScaledSettings // beginDefinition;

downScaledSettings[ settings_Association ] := <|
    settings,
    Floor[ $notebookContextLimitScale * KeyTake[ notebookContextLimits @ settings, $downScaledSettings ] ]
|>;

downScaledSettings // endDefinition;


notebookContextLimits // beginDefinition;

notebookContextLimits[ settings: KeyValuePattern[ "MaxContextTokens" -> n_? NumberQ ] ] := <|
    settings,
    "MaxCellStringLength" -> makeCellStringBudget @ settings,
    "MaxContextTokens"    -> Min[ n, $maxNotebookContextTokens ]
|>;

notebookContextLimits[ settings_Association ] := settings;

notebookContextLimits // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withNotebookContextBudget*)
(* In a chat, the notebook context is serialized with its own token budget of $maxNotebookContextTokens instead of
   what's left of the chat's budget, so it doesn't grow with larger chat budgets, and it's serialized the same way in
   every request (e.g. after tool calls) and after the history is trimmed: *)
withNotebookContextBudget // beginDefinition;
withNotebookContextBudget // Attributes = { HoldFirst };

withNotebookContextBudget[ eval_ ] :=
    Block[
        {
            $tokenBudget      = $maxNotebookContextTokens,
            $tokenPressure    = 0.0,
            $cellStringBudget = $initialCellStringBudget
        },
        eval
    ];

withNotebookContextBudget // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractSelectionPrompt*)
extractSelectionPrompt // beginDefinition;

extractSelectionPrompt[ prompt_String ] := Enclose[
    Catch @ Module[ { selections, selected },
        selections = StringCases[ prompt, $leftSelectionIndicator ~~ s___ ~~ $rightSelectionIndicator :> s, 1 ];
        If[ selections === { }, Throw @ None ];
        selected = StringTrim @ stripRawBoxes @ selectedText @ ConfirmBy[ First @ selections, StringQ, "Selected" ];
        If[ selected === "", Throw @ None, selected ]
    ],
    throwInternalFailure
];

extractSelectionPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*processContextPromptString*)
processContextPromptString // beginDefinition;

processContextPromptString[ prompt_String ] := Enclose[
    Module[ { noXML, noSelection },
        noXML = ConfirmBy[ stripRawBoxes @ stripCellXML @ prompt, StringQ, "NoXML" ];
        noSelection = ConfirmBy[ noXML, StringQ, "NoSelection" ];
        ConfirmBy[ mergeCodeBlocks @ noSelection, StringQ, "Merged" ]
    ],
    throwInternalFailure
];

processContextPromptString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*stripCellXML*)
stripCellXML // beginDefinition;
stripCellXML[ prompt_String ] := StringDelete[ prompt, { "<cell" ~~ Except[ "\n" ]... ~~ ">\n", "\n</cell>" } ];
stripCellXML // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*stripRawBoxes*)
(* The prompts for searches are plain text: typeset content of the cell syntax (<RawBoxes>) has no text that is worth
   searching for: *)
stripRawBoxes // beginDefinition;

stripRawBoxes[ text_String ] :=
    If[ TrueQ @ $includeCellXML, StringDelete[ text, RegularExpression[ "(?s)" <> $rawBoxesTag ] ], text ];

stripRawBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*selectedText*)
(* In the cell syntax, selected cells have their tags between the selection markers, which are not selected text: *)
selectedText // beginDefinition;
selectedText[ text_String ] := If[ TrueQ @ $includeCellXML, stripCellXML @ text, text ];
selectedText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*postProcessNotebookContextString*)
postProcessNotebookContextString // beginDefinition;

postProcessNotebookContextString[ prompt_String, string_String ] /; ! $notebookInstructionsPrompt :=
    prompt;

postProcessNotebookContextString[ prompt_String, string_String ] :=
    Module[ { selected, selectedString },
        selected = StringCases[ string, $leftSelectionIndicator ~~ s__ ~~ $rightSelectionIndicator :> s, 1 ];
        selectedString = Replace[ First[ selected, None ], s_String :> selectedText @ s ];
        If[ StringQ @ selectedString && StringLength @ selectedString < 100,
            StringJoin[
                prompt,
                "\n\nReminder: The user's currently selected text is: \"",
                StringTrim @ selectedString,
                "\""
            ],
            prompt
        ]
    ];

postProcessNotebookContextString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*applyNotebookContextTemplate*)
applyNotebookContextTemplate // beginDefinition;

applyNotebookContextTemplate[ string_String ] /; ! $notebookInstructionsPrompt :=
    string;

applyNotebookContextTemplate[ string_String ] :=
    applyNotebookContextTemplate[ string, $currentSelectionIndicator ];

applyNotebookContextTemplate[ string_String, { before_String, after_String } ] :=
    applyNotebookContextTemplate[ string, before <> "..." <> after ];

applyNotebookContextTemplate[ string_String, indicator_String ] :=
    With[ { meta = $notebookMetadataString },
        TemplateApply[
            $notebookContextTemplate,
            <|
                "SelectionIndicator" -> indicator,
                "NotebookContent"    -> string,
                "NotebookMetadata"   -> If[ StringQ @ meta, "\n"<>meta<>"\n", "" ]
            |>
        ]
    ];

applyNotebookContextTemplate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*insertSelectionIndicator*)
insertSelectionIndicator // beginDefinition;

(* In the cell syntax, a cell that is selected as a whole has the markers around it, as cells (see fullSelection): *)
insertSelectionIndicator[ { { beforeCells___Cell }, { selectedCell_Cell }, { afterCells___Cell } } ] :=
    With[ { info = $selectionInfo },
        Flatten @ { beforeCells, insertSelectionMarkers[ selectedCell, info ], afterCells } /; AssociationQ @ info
    ];

insertSelectionIndicator[ cells_ ] :=
    insertSelectionIndicator[ cells, $currentSelectionIndicator ];

(* No selection markers, e.g. when the NotebookReader tool reads the notebook from the beginning: *)
insertSelectionIndicator[ { before_List, selected_List, after_List }, None ] :=
    Join[ before, selected, after ];

insertSelectionIndicator[
    { { beforeCells___Cell }, { }, { afterCells___Cell } },
    { before_String, after_String }
] := {
    beforeCells,
    Cell @ Verbatim[ before<>after ],
    afterCells
};

insertSelectionIndicator[
    { { beforeCells___Cell }, { selectedCells__Cell }, { afterCells___Cell } },
    { before_String, after_String }
] := {
    beforeCells,
    Cell @ Verbatim @ before,
    selectedCells,
    Cell @ Verbatim @ after,
    afterCells
};

insertSelectionIndicator[
    { { beforeCells___Cell }, { selectedCells___Cell }, { afterCells___Cell } },
    before_String
] := {
    beforeCells,
    Cell @ Verbatim @ before,
    selectedCells,
    afterCells
};

insertSelectionIndicator // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*selectContextCells*)
selectContextCells // beginDefinition;

selectContextCells[ nbo_NotebookObject ] /; TrueQ @ $SidebarChat :=
    If[ savedSelectionContextQ @ $sidebarSelectionContext,
        removeMissingContextCells[ nbo, $sidebarSelectionContext ],
        With[ { context = selectSidebarContextCells @ nbo },
            If[ TrueQ @ $chatState, $sidebarSelectionContext = context ];
            context
        ]
    ];

selectContextCells[ nbo_NotebookObject ] :=
    selectContextCells @ Cells @ nbo;

selectContextCells[ { } ] :=
    None;

selectContextCells[ cells: { __CellObject } ] :=
    selectContextCells @ cellInformation @ cells;

selectContextCells[ info: { __Association } ] := Module[ { cursor, i, n },
    cursor = Lookup[ info, "CursorPosition", None ];
    Which[
        (* The cell above the cursor isn't in the list if it was written after the cells were listed, e.g. an output: *)
        IntegerQ[ i = firstCursorIndex[ cursor, "AboveCell" ] ],
            selectContextCells0 @ <|
                "Before"   -> Take[ info, i - 1 ],
                "Selected" -> { },
                "After"    -> Drop[ info, i - 1 ]
            |>,

        IntegerQ[ i = firstCursorIndex[ cursor, "BelowCell" ] ],
            selectContextCells0 @ <| "Before" -> Take[ info, i ], "Selected" -> { }, "After" -> Drop[ info, i ] |>,

        IntegerQ[ i = firstCursorIndex[ cursor, _List ] ],
            selectContextCells0 @ <|
                "Before"   -> Take[ info, i - 1 ],
                "Selected" -> { info[[ i ]] },
                "After"    -> Drop[ info, i ]
            |>,

        IntegerQ[ i = firstCursorIndex[ cursor, "CellBracket" ] ],
            n = LengthWhile[ Drop[ cursor, i - 1 ], # === "CellBracket" & ];
            selectContextCells0 @ <|
                "Before"   -> Take[ info, i - 1 ],
                "Selected" -> Take[ info, { i, i + n - 1 } ],
                "After"    -> Drop[ info, i + n - 1 ]
            |>,

        MatchQ[ cursor, { None... } ],
            selectContextCells0 @ <| "Before" -> info, "Selected" -> { }, "After" -> { } |>,

        True,
            throwInternalFailure[ selectContextCells @ info, cursorFailureData @ info ]
    ]
];

selectContextCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cursorFailureData*)
(* The cursor positions for the failure report, which only has room for the information of the first cell. "Current" is
   read again from the front end: if it differs from "Received", the cells or the selection changed in the meantime. *)
cursorFailureData // beginDefinition;

cursorFailureData[ info: { first_Association, ___ } ] := <|
    "Received" -> cursorSummary @ info,
    "Current"  -> cursorSummary @ Cells @ parentNotebook @ first[ "CellObject" ]
|>;

cursorFailureData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cursorSummary*)
(* The number of cells, and the cursor position and style of those that have a cursor position and of the cells before
   them, by index: *)
cursorSummary // beginDefinition;

cursorSummary[ cells: { __CellObject } ] :=
    cursorSummary @ cellInformation @ cells;

cursorSummary[ info: { __Association } ] := Module[ { cells, cursor },
    cells  = AssociationThread[ Range @ Length @ info, Lookup[ info, { "CursorPosition", "Style" }, None ] ];
    cursor = Keys @ DeleteCases[ cells, { None, _ } ];
    <| "CellCount" -> Length @ info, "Cursor" -> KeyTake[ cells, Union[ cursor - 1, cursor ] ] |>
];

(* The notebook was closed, or its first cell, which is used to find it, was deleted: *)
cursorSummary[ other_ ] := other;

cursorSummary // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*savedSelectionContextQ*)
savedSelectionContextQ // beginDefinition;
savedSelectionContextQ[ KeyValuePattern @ { "Before" -> _List, "Selected" -> _List, "After" -> _List } ] := True;
savedSelectionContextQ[ _ ] := False;
savedSelectionContextQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeMissingContextCells*)
removeMissingContextCells // beginDefinition;

removeMissingContextCells[ nbo_NotebookObject, context_Association ] :=
    With[ { existing = AssociationThread[ Cells @ nbo -> True ] },
        Select[ Lookup[ existing, #, False ] & ] /@ context
    ];

removeMissingContextCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*selectSidebarContextCells*)
selectSidebarContextCells // beginDefinition;

selectSidebarContextCells[ nbo_NotebookObject ] :=
Module[
    {
        sidebarCell, selectionAtTimeOfInputConfirmation, allCells, firstBeforeCell, selectedCells, firstAfterCell,
        context
    },
    (* The TaggingRules of the sidebar cell contains the selection objects at the time the sidebar input field content was confirmed *)
    sidebarCell = sidebarCellObject @ nbo;
    selectionAtTimeOfInputConfirmation = CurrentValue[ sidebarCell, { TaggingRules, "CurrentSelections" } ];

    allCells = Cells @ nbo;
    If[ Not @ AssociationQ @ selectionAtTimeOfInputConfirmation,
        Return @ boundedContextCells @ <| "Before" -> allCells, "Selected" -> { }, "After" -> { } |>
    ];

    (* One front end request, since the user can go on typing in the sidebar, and a key that is pressed while the notebook's
       selection is restored would replace the selected text there: *)
    With[ { s = selectionAtTimeOfInputConfirmation[[2]] }, (* FIXME use Lookup instead of part to get remnant selection *)
        { selectedCells, firstBeforeCell, firstAfterCell } = Rest @ keepSelection[
            sidebarCell,
            {
                FrontEnd`SetValue @ FEPrivate`SetCurrentSelections @ Association[ "ActiveSelection" -> s ],
                FrontEnd`Cells @ FrontEnd`NotebookSelection @ nbo,
                FrontEnd`Value @ PreviousCell @ NotebookSelection @ nbo,
                FrontEnd`Value @ NextCell @ NotebookSelection @ nbo
            }
        ]
    ];
    With[ { s = selectionAtTimeOfInputConfirmation }, FE`Evaluate @ FEPrivate`ReleaseSelectionObjects @ s ];
    setCurrentValue[ sidebarCell, { TaggingRules, "CurrentSelections" }, Inherited ];

    (* It is possible that there is no main notebook selection: default to all cells as "Before" *)
    context = If[ firstBeforeCell === None && firstAfterCell === None && selectedCells === { },
        <| "Before" -> allCells, "Selected" -> { }, "After" -> { } |>,
        <|
            "Before" -> With[ { p = FirstPosition[ allCells, firstBeforeCell, None ] },
                If[ p =!= None, Extract[ allCells, { ;; p[[1]] } ], { } ] ],
            "Selected" -> selectedCells,
            "After" -> With[ { p = FirstPosition[ allCells, firstAfterCell, None ] },
                If[ p =!= None, Extract[ allCells, { p[[1]] ;; } ], { } ] ]
        |>
    ];
    boundedContextCells @ context
];

selectSidebarContextCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*boundedContextCells*)
boundedContextCells // beginDefinition;

boundedContextCells[ KeyValuePattern @ {
    "Before"   -> before_List,
    "Selected" -> selected_List,
    "After"    -> after_List
} ] := <|
    "Before"   -> Reverse @ takeIncludedCells[ Reverse @ before, $maxCellsBeforeSelection ],
    "Selected" -> includedCellObjects @ selected,
    "After"    -> takeIncludedCells[ after, $maxCellsAfterSelection ]
|>;

boundedContextCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*takeIncludedCells*)
takeIncludedCells // beginDefinition;

takeIncludedCells[ cells: { ___CellObject }, n: _Integer? NonNegative | Infinity ] :=
    Module[ { taken, rest, chunk },
        taken = { };
        rest  = cells;
        While[ Length @ taken < n && rest =!= { },
            chunk = Take[ rest, UpTo[ n ] ];
            rest  = Drop[ rest, Length @ chunk ];
            taken = Join[ taken, includedCellObjects @ chunk ]
        ];
        Take[ taken, UpTo[ n ] ]
    ];

takeIncludedCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*includedCellObjects*)
includedCellObjects // beginDefinition;

includedCellObjects[ { } ] := { };

includedCellObjects[ cells: { __CellObject } ] :=
    Cases[ filterChatCells @ cellInformation @ cells, KeyValuePattern[ "CellObject" -> cell_CellObject ] :> cell ];

includedCellObjects // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*selectContextCells0*)
selectContextCells0 // beginDefinition;

selectContextCells0[ KeyValuePattern @ {
    "Before"   -> before0_List,
    "Selected" -> current_List,
    "After"    -> after0_List
} ] :=
    Module[ { before, after },
        before = Reverse @ Take[ Reverse @ filterChatCells @ before0, UpTo[ $maxCellsBeforeSelection ] ];
        after = Take[ filterChatCells @ after0, UpTo[ $maxCellsAfterSelection ] ];
        Map[
            Cases[ KeyValuePattern[ "CellObject" -> cell_CellObject ] :> cell ],
            <| "Before" -> before, "Selected" -> filterChatCells @ current, "After" -> after |>
        ]
    ];

selectContextCells0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*firstCursorIndex*)
firstCursorIndex // beginDefinition;
firstCursorIndex[ cursor_List, patt_ ] := First @ FirstPosition[ cursor, patt, { None }, { 1 }, Heads -> False ];
firstCursorIndex // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getUserNotebook*)
getUserNotebook // beginDefinition;
getUserNotebook[ ] := FirstCase[ getUserNotebooks[ ], _NotebookObject, None ];
getUserNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getUserNotebookInformation*)
getUserNotebookInformation // beginDefinition;

getUserNotebookInformation[ ] := Enclose[
    FirstCase[
        ConfirmMatch[ SourceNotebookObjectInformation[ ], { ___Association }, "NotebookInformation" ],
        info: KeyValuePattern @ { "Included" -> True, "NotebookObject" -> nbo_NotebookObject } :> { nbo, info },
        { None, None }
    ],
    throwInternalFailure
];

getUserNotebookInformation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getUserNotebooks*)
getUserNotebooks // beginDefinition;

getUserNotebooks[ ] := Enclose[
    Cases[
        ConfirmMatch[ SourceNotebookObjectInformation[ ], { ___Association }, "NotebookInformation" ],
        KeyValuePattern @ { "Included" -> True, "NotebookObject" -> nbo_NotebookObject } :> nbo
    ],
    throwInternalFailure
];

getUserNotebooks // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*insertSelectionMarkers*)
insertSelectionMarkers // beginDefinition;

insertSelectionMarkers[ cell_CellObject ] :=
    insertSelectionMarkers[ NotebookRead @ cell, cellInformation @ cell ];

insertSelectionMarkers[ cell_, KeyValuePattern[ "CursorPosition" -> pos_ ] ] :=
    insertSelectionMarkers[ cell, pos ];

insertSelectionMarkers[ cell: Cell[ content_, a___ ], { before0_Integer, after0_Integer } ] :=
    Module[ { before, after, result },
        before = before0;
        after = after0;
        result = Catch[ insertSelectionMarkers0[ { before, after }, content ], $insertTag ];
        Which[
            MissingQ @ result,       fullSelection @ cell,
            TrueQ @ $includeCellXML, placeSelectionMarkers[ cell, result ],
            True,                    Cell[ result, a ]
        ]
    ];

insertSelectionMarkers[ cell_, "CellBracket"|None ] :=
    fullSelection @ cell;

insertSelectionMarkers // endDefinition;


insertSelectionMarkers0 // beginDefinition;
insertSelectionMarkers0 // Attributes = { HoldFirst };

insertSelectionMarkers0[ state_, (h: BoxData|TextData|RowBox|StyleBox)[ box_, a___ ] ] :=
    h[ insertSelectionMarkers0[ state, box ], a ];

insertSelectionMarkers0[ { before_, after_ }, cell_Cell ] :=
    WithCleanup[
        cell,
        before -= 1;
        after  -= 1;
    ];

insertSelectionMarkers0[ state_, boxes_List ] :=
    insertSelectionMarkers0[ state, # ] & /@ boxes;

(* In the cell syntax a marker is an item of its own (Verbatim), which CellToString writes as it is: in a string it
   would be content, which an exact body escapes. The string is split where the markers go (a caret is one marker),
   and placeSelectionMarkers puts the pieces where the string was. *)
insertSelectionMarkers0[ { before_, after_ }, str_String ] /; TrueQ @ $includeCellXML :=
    With[
        {
            len   = StringLength @ str,
            marks = SortBy[
                Select[
                    If[ before === after,
                        { { before, $leftSelectionIndicator <> $rightSelectionIndicator } },
                        { { before, $leftSelectionIndicator }, { after, $rightSelectionIndicator } }
                    ],
                    0 <= First @ # <= StringLength @ str &
                ],
                First
            ]
        },
        WithCleanup[
            If[ marks === { },
                str,
                markedString @@ DeleteCases[
                    Riffle[
                        StringTake[ str, Transpose @ { Prepend[ marks[[ All, 1 ]], 0 ] + 1, Append[ marks[[ All, 1 ]], len ] } ],
                        Verbatim /@ marks[[ All, 2 ]]
                    ],
                    ""
                ]
            ],
            (* A marker that is placed is not placed again: *)
            If[ 0 <= before <= len, before = -1 ];
            If[ 0 <= after  <= len, after  = -1 ];
            before -= len;
            after  -= len;
        ]
    ];

insertSelectionMarkers0[ { before_, after_ }, str_String ] :=
    With[ { len = StringLength @ str },
        WithCleanup[
            Which[
                (* selection caret is in range and between characters *)
                0 <= before <= len && before === after,
                WithCleanup[
                    StringInsert[ str, $leftSelectionIndicator<>$rightSelectionIndicator, before + 1 ],
                    before = after = -1
                ],

                (* both are in range of current string *)
                0 <= before <= len && 0 <= after <= len,
                WithCleanup[
                    StringInsert[
                        StringInsert[ str, $rightSelectionIndicator, after + 1 ],
                        $leftSelectionIndicator,
                        before + 1
                    ],
                    before = after = -1
                ],

                (* beginning of selection is in range *)
                0 <= before <= len,
                WithCleanup[
                    StringInsert[ str, $leftSelectionIndicator, before + 1 ],
                    before = -1
                ],

                (* end of selection is in range *)
                0 <= after <= len,
                WithCleanup[
                    StringInsert[ str, $rightSelectionIndicator, after + 1 ],
                    after = -1
                ],

                (* selection is not in range *)
                True,
                str
            ],

            (* update counters *)
            before -= len;
            after  -= len;
        ]
    ];

insertSelectionMarkers0[ { _? Negative, _? Negative }, box_ ] :=
    box;

insertSelectionMarkers0[ ___ ] :=
    Throw[ Missing[ "FullSelection" ], $insertTag ];

insertSelectionMarkers0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*placeSelectionMarkers*)
(* The cell with the pieces of its marked strings (insertSelectionMarkers0 in the cell syntax) in place: in the list
   that had the string, or as the list of a string that was the whole text or boxes. A StyleBox stays one piece: the
   end of a selection in it goes after it, and its start or a caret before it. Boxes in a cell of text are not written
   as text or code, so a marker has no place in them, and the whole cell is selected.
   Not handled: in code that is boxes, where a marker splits something that the reader writes as one piece (an
   operator of several characters, an escape), the body is not what the tools read for the cell, and an edit has to
   read the cell first. *)
placeSelectionMarkers // beginDefinition;

(* A string that is the whole content of a code cell (e.g. of a Program cell) is written as it is (see exactBody), and
   so are its pieces when they are Verbatim (in BoxData[RowBox[...]]), with the markers between them. A string that is
   written as a <RawBoxes> has no place for a marker, and the whole cell is selected. ($$plainStringStyle has no value
   yet when this file is loaded, so the style is matched in the condition.) *)
placeSelectionMarkers[ cell: Cell[ content_String, a___ ], markedString[ pieces__ ] ] /;
    MatchQ[ cell, Cell[ _, ___, $$plainStringStyle, ___ ] ] :=
        If[ unwritableTextQ @ content,
            fullSelection @ cell,
            Cell[ BoxData @ RowBox @ Replace[ { pieces }, piece_String :> Verbatim @ piece, { 1 } ], a ]
        ];

placeSelectionMarkers[ cell: Cell[ content_, a___ ], marked_ ] :=
    With[ { code = MatchQ[ cell, Cell[ _, ___, $$plainStringStyle, ___ ] ] },
        If[ MatchQ[ content, _BoxData ] && ! code,
            fullSelection @ cell,
            Cell[
                ReplaceRepeated[
                    Replace[ marked, m_markedString :> TextData @ m ],
                    {
                        box_StyleBox /; ! FreeQ[ box, _markedString ] :> markedString[
                            Sequence @@ Cases[ box, Verbatim[ Verbatim ][ Except[ $rightSelectionIndicator ] ], Infinity ],
                            box /. markedString[ pieces__ ] :> StringJoin @ Cases[ { pieces }, _String ],
                            Sequence @@ Cases[ box, Verbatim[ Verbatim ][ $rightSelectionIndicator ], Infinity ]
                        ],
                        { b___, markedString[ pieces__ ], c___ } :> { b, pieces, c },
                        TextData[ markedString[ pieces__ ], b___ ] :> TextData[ { pieces }, b ],
                        BoxData[ markedString[ pieces__ ], b___ ] :> BoxData[ RowBox @ { pieces }, b ]
                    }
                ],
                a
            ]
        ]
    ];

placeSelectionMarkers // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fullSelection*)
fullSelection // beginDefinition;

(* In the cell syntax the markers of a cell that is selected as a whole are lines around its tags: *)
fullSelection[ cell_Cell ] /; TrueQ @ $includeCellXML :=
    { Cell @ Verbatim @ $leftSelectionIndicator, cell, Cell @ Verbatim @ $rightSelectionIndicator };

fullSelection[ Cell[ a_, b___ ] ] := Cell[ fullSelection @ a, b ];
fullSelection[ text_String ] := TextData @ { $leftSelectionIndicator, text, $rightSelectionIndicator };
fullSelection[ BoxData[ { a___ }, b___ ] ] := BoxData[ { $leftSelectionIndicator, a, $rightSelectionIndicator }, b ];
fullSelection[ BoxData[ a_, b___ ] ] := BoxData[ RowBox @ { $leftSelectionIndicator, a, $rightSelectionIndicator }, b ];
fullSelection[ TextData[ text_ ] ] := TextData @ Flatten @ { $leftSelectionIndicator, text, $rightSelectionIndicator };
fullSelection[ RawData[ s_String ] ] := RawData @ StringJoin[ $leftSelectionIndicator, s, $rightSelectionIndicator ];
fullSelection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook Context with Prompt Cache Optimization*)
(* With prompt cache optimization, the notebook context of sidebar and workspace chats is not added to the system prompt
   of every request. Instead, it is sent once per conversation with the turn messages of the first input (see
   addTurnMessages in PromptCache.wl). Later inputs only get a short notice when the user's selection moved or the
   notebook changed since then, and the AI can read the current content with the NotebookReader tool if it needs to
   (in a chat with the notebook tools, with ReadCells and cells "selection"; see selectionReaderTool). Without such a
   tool, the full context is sent again instead.

   The context message and the notices record the state of the notebook they describe ("NotebookContextState"), so the
   state the AI last heard about is the one in the latest of these messages in the history. If the history has no
   notebook context (e.g. because its turn records are gone after restarting the kernel), the full context is sent
   again. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Configuration*)
$notebookContextImagesLabel = "\
[Original images for the image links in the notebook content above. Each image follows its link.]";

$notebookChangeHintTemplate = StringTemplate[ "\
<system-hint>
Since your last response, `1`, so the notebook content you saw earlier may be out of date. `2`
</system-hint>" ];

(* The content hash also changes with some notebook options (e.g. the window size), so "Content" is worded neutrally: *)
$notebookChangeDescriptions = <|
    "Notebook"  -> "the user switched to a different notebook (`1`)",
    "Selection" -> "the user moved their selection in the notebook",
    "Content"   -> "the notebook has changed"
|>;

(* Users often refer to their selection without saying so (e.g. "And this one?"), so that case is spelled out. The slot
   is the tool that shows the selection in this chat (selectionReaderTool): *)
$notebookReaderHint = StringTemplate[ "\
If the user's message refers to the notebook or to something they selected (for example \"this\", \"this cell\" or \
\"here\"), use the `1` to see its current state before you respond. Otherwise, ignore this notice and don't \
read the notebook." ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookContextTurnMessages*)
notebookContextTurnMessages // beginDefinition;

notebookContextTurnMessages[ settings_Association, messages_List ] /;
    TrueQ[ ($WorkspaceChat || $SidebarChat) && settings[ "AllowSelectionContext" ] ] :=
        LogChatTiming[ notebookContextTurnMessages0[ settings, messages ], "NotebookContextTurnMessages" ];

notebookContextTurnMessages[ settings_, messages_ ] :=
    { };

notebookContextTurnMessages // endDefinition;


notebookContextTurnMessages0 // beginDefinition;

notebookContextTurnMessages0[ settings_Association, messages_List ] := Enclose[
    Module[ { data },
        data = ConfirmMatch[ notebookSelectionData @ settings, _Association|None, "Data" ];
        If[ data === None,
            { },
            Join[
                ConfirmMatch[ notebookContextMessages[ settings, messages, data ], { ___Association }, "Context" ],
                ConfirmMatch[
                    notebookSkillMessages[ settings, messages, data[ "Notebook" ], data[ "Info" ] ],
                    { ___Association },
                    "Skills"
                ]
            ]
        ]
    ],
    throwInternalFailure
];

notebookContextTurnMessages0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookContextMessages*)
notebookContextMessages // beginDefinition;

notebookContextMessages[ settings_Association, messages_List, data_Association ] := Enclose[
    Catch @ Module[ { previous, state, changes },
        If[ ! MemberQ[ messages, KeyValuePattern[ "NotebookContext" -> True ] ],
            Throw @ fullNotebookContextMessages[ settings, data ]
        ];

        previous = Last[ Cases[ messages, KeyValuePattern[ "NotebookContextState" -> s_Association ] :> s ], None ];
        If[ ! AssociationQ @ previous, Throw @ { } ];

        changes = notebookContextChanges[ previous[ "Fingerprint" ], notebookFingerprint @ data ];

        If[ changes === { },
            (* Prompt generators use these for searches (see insertContextPrompt in VectorDatabases.wl): *)
            $contextPrompt   = previous[ "ContextPrompt"   ];
            $selectionPrompt = previous[ "SelectionPrompt" ];
            Throw @ { }
        ];

        (* Without a tool that shows the selection, the AI can't see the changes otherwise: *)
        If[ selectionReaderTool[ ] === None, Throw @ fullNotebookContextMessages[ settings, data ] ];

        (* Update the prompts for searches with a smaller context around the current selection. It is not sent, so the
           base prompt components it needs are not kept, and the notebook tools must not take its cells for seen: *)
        withoutCollectingBasePrompts @ contextFromSelectionData[
            data[ "Notebook" ],
            data[ "Info" ],
            selectionNeighborhood @ data,
            <| settings, "Multimodal" -> False |>,
            False
        ];

        state = ConfirmBy[ notebookContextState @ data, AssociationQ, "State" ];
        { notebookChangeHint[ changes, data, state ] }
    ],
    throwInternalFailure
];

notebookContextMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*contextFromSelectionData*)
(* Like getContextFromSelection, but for selection data that has already been determined. The cells of a context that is
   not sent don't count as seen by the model: *)
contextFromSelectionData // beginDefinition;

contextFromSelectionData[ nbo_, info_, selectionData_, settings_ ] :=
    contextFromSelectionData[ nbo, info, selectionData, settings, True ];

contextFromSelectionData[
    nbo_NotebookObject,
    info_,
    selectionData_Association,
    settings0_Association,
    sent: True|False
] := Enclose[
    Block[
        {
            (* The context is sent again unchanged in later requests, where relative times would be out of date: *)
            $includeRelativeTimes   = False,
            $notebookMetadataString
        },
        (* Set here, since Block initializers are evaluated before $includeRelativeTimes is changed: *)
        $notebookMetadataString = getNotebookMetadataString[ nbo, info ];
        Module[ { settings },
            settings = ConfirmBy[ downScaledSettings @ settings0, AssociationQ, "Settings" ];
            ConfirmBy[
                Block[ { $recordSeenCells = sent },
                    withContextCellSyntax[
                        nbo,
                        withNotebookContextBudget @ getContextFromSelection0[
                            If[ sent, addSectionCells[ nbo, selectionData ], selectionData ],
                            settings
                        ]
                    ]
                ],
                StringQ,
                "Context"
            ]
        ]
    ],
    throwInternalFailure
];

contextFromSelectionData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookSelectionData*)
notebookSelectionData // beginDefinition;

notebookSelectionData[ settings_Association ] := Enclose[
    Module[ { nbo, info, selectionData },
        { nbo, info } = contextNotebook @ settings;
        selectionData = If[ MatchQ[ nbo, _NotebookObject ], LogChatTiming @ selectContextCells @ nbo, None ];
        If[ AssociationQ @ selectionData,
            <| "Notebook" -> nbo, "Info" -> info, "SelectionData" -> selectionData |>,
            None
        ]
    ],
    throwInternalFailure
];

notebookSelectionData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fullNotebookContextMessages*)
fullNotebookContextMessages // beginDefinition;

fullNotebookContextMessages[ settings_, data_Association ] := Enclose[
    Block[ { $contextImages = { } },
        Module[ { context, images },
            context = ConfirmBy[
                contextFromSelectionData[ data[ "Notebook" ], data[ "Info" ], data[ "SelectionData" ], settings ],
                StringQ,
                "Context"
            ];
            images = ConfirmMatch[ $contextImages, { ___List }, "Images" ];
            Flatten @ {
                <|
                    "Role"                 -> "System",
                    "Content"              -> context,
                    "Temporary"            -> True,
                    "PromptCache"          -> True,
                    "NotebookContext"      -> True,
                    "NotebookContextState" -> ConfirmBy[ notebookContextState @ data, AssociationQ, "State" ]
                |>,
                If[ images === { }, Nothing, notebookContextImageMessage @ images ]
            }
        ]
    ],
    throwInternalFailure
];

fullNotebookContextMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookContextImageMessage*)
(* Images can't be part of system messages, so they are sent in a separate user message: *)
notebookContextImageMessage // beginDefinition;

notebookContextImageMessage[ images_List ] := <|
    "Role"            -> "User",
    "Content"         -> Flatten @ {
        <|
            "Type" -> "Text",
            "Data" -> $notebookContextImagesLabel
        |>,
        Replace[
            images,
            {
                { link_String, img_ } :> { <| "Type" -> "Text", "Data" -> "\n" <> link |>, img },
                { _, img_ } :> img
            },
            { 1 }
        ]
    },
    "Temporary"       -> True,
    "PromptCache"     -> True,
    "NotebookContext" -> True
|>;

notebookContextImageMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookContextState*)
(* What a context message or a notice tells the AI about the notebook, and the prompts used for searches with it: *)
notebookContextState // beginDefinition;

notebookContextState[ data_Association ] := <|
    "Fingerprint"     -> notebookFingerprint @ data,
    "ContextPrompt"   -> $contextPrompt,
    "SelectionPrompt" -> $selectionPrompt
|>;

notebookContextState // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookFingerprint*)
(* Cheap values that tell whether the user switched notebooks, moved their selection, or changed the notebook: *)
notebookFingerprint // beginDefinition;

notebookFingerprint[ KeyValuePattern @ { "Notebook" -> nbo_NotebookObject, "SelectionData" -> selection_Association } ] := <|
    "Notebook"  -> nbo,
    "Content"   -> notebookContentHash @ nbo,
    "Selection" -> {
        selection[ "Selected" ],
        Last[ selection[ "Before" ], None ],
        First[ selection[ "After" ], None ],
        Replace[ selection[ "Selected" ], { { cell_CellObject } :> cellInformation[ cell, { "CursorPosition" } ], _ -> None } ]
    }
|>;

notebookFingerprint // endDefinition;


notebookContentHash // beginDefinition;

(* NOTE: this also changes with some notebook options, e.g. when the window is resized: *)
notebookContentHash[ nbo_NotebookObject ] :=
    Replace[ FrontEndExecute @ FrontEnd`CryptoHash @ nbo, { KeyValuePattern[ "DirtiableContentsHash" -> h_ ] :> h, _ -> None } ];

notebookContentHash // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookContextChanges*)
notebookContextChanges // beginDefinition;

notebookContextChanges[ old_Association, new_Association ] :=
    If[ old[ "Notebook" ] =!= new[ "Notebook" ],
        { "Notebook" },
        Select[ { "Selection", "Content" }, old[ # ] =!= new[ # ] & ]
    ];

notebookContextChanges[ _, _ ] := { };

notebookContextChanges // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*notebookChangeHint*)
notebookChangeHint // beginDefinition;

notebookChangeHint[ changes_List, data_Association, state_Association ] := <|
    "Role"                 -> "System",
    "Content"              -> TemplateApply[
        $notebookChangeHintTemplate,
        {
            StringRiffle[
                Replace[
                    Lookup[ $notebookChangeDescriptions, changes ],
                    s_String :> TemplateApply[ s, { notebookTitle @ data } ],
                    { 1 }
                ],
                " and "
            ],
            TemplateApply[ $notebookReaderHint, { selectionReaderTool[ ] } ]
        }
    ],
    "Temporary"            -> True,
    "PromptCache"          -> True,
    "NotebookContextState" -> state
|>;

notebookChangeHint // endDefinition;


(* The tool that shows where the user's selection is now, as the notice names it for the model, or None if the chat has
   none: NotebookReader, or ReadCells in a chat with the notebook tools, which doesn't get NotebookReader (see
   selectTools in Tools/Common.wl): *)
selectionReaderTool // beginDefinition;

selectionReaderTool[ ] := Which[
    toolSelectedQ[ "NotebookReader" ], catalogToolName[ "NotebookReader" ] <> " tool",
    toolSelectedQ[ "ReadCells" ], catalogToolName[ "ReadCells" ] <> " tool with cells \"selection\"",
    True, None
];

selectionReaderTool // endDefinition;


notebookTitle // beginDefinition;
notebookTitle[ KeyValuePattern[ "Info" -> KeyValuePattern[ "WindowTitle" -> title_String ] ] ] := "\"" <> title <> "\"";
notebookTitle[ KeyValuePattern[ "Notebook" -> nbo_NotebookObject ] ] := ToString[ nbo, InputForm ];
notebookTitle // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*selectionNeighborhood*)
(* A few cells around the selection, used to update the prompts for searches when the selection or content changed: *)
selectionNeighborhood // beginDefinition;

selectionNeighborhood[ KeyValuePattern[ "SelectionData" -> selection_Association ] ] := <|
    "Before"   -> Take[ selection[ "Before" ], -Min[ 3, Length @ selection[ "Before" ] ] ],
    "Selected" -> selection[ "Selected" ],
    "After"    -> Take[ selection[ "After" ], UpTo[ 1 ] ]
|>;

selectionNeighborhood // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*NotebookReader Tool*)
$noUserNotebookMessage = "There is no notebook to read: the user does not currently have a notebook open.";
$emptyUserNotebookMessage = "The user's notebook is empty.";

$notebookReaderPageTemplate = StringTemplate[ "\
Below is the content of the user's notebook, cells %%First%% to %%Last%% of %%Total%%.

<notebook>
<metadata>
%%NotebookMetadata%%
</metadata>
<content>
%%NotebookContent%%
</content>
</notebook>

%%Paging%%", Delimiters -> "%%" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*readUserNotebook*)
(* Gives the current content of the user's notebook for the NotebookReader tool, from the same notebook and in the same
   format as the automatic notebook context (see withContextCellSyntax). The ReadCells tool gives the "selection" scope
   for its cells "selection" (readCells in Tools/NotebookTools.wl): *)
readUserNotebook // beginDefinition;

readUserNotebook[ settings_Association, scope: "selection"|"all", offset_Integer? Positive ] :=
    readUserNotebook[ settings, scope, offset, contextNotebook @ settings ];

readUserNotebook[ settings_, scope_, offset_, { nbo_NotebookObject, info_ } ] :=
    Block[
        {
            (* Leave the chat's own notebook context state as it is: *)
            $contextImages, $contextPrompt, $selectionPrompt, $lastContextPrompt, $lastSelectionPrompt,
            $includeRelativeTimes = False
        },
        (* During a chat, serializing cells would otherwise use (and use up) what's left of the chat's token budget, so
           the size of the result would depend on how long the chat is: *)
        withTokenBudget[ downScaledSettings @ settings, readUserNotebook0[ nbo, info, settings, scope, offset ] ]
    ];

readUserNotebook[ _, _, _, _ ] :=
    $noUserNotebookMessage;

readUserNotebook // endDefinition;


readUserNotebook0 // beginDefinition;

(* The cells around the user's selection, as given by the automatic notebook context: *)
readUserNotebook0[ nbo_, info_, settings_, "selection", _ ] :=
    Replace[ getContextFromSelection[ None, nbo, info, settings ], None -> $emptyUserNotebookMessage ];

(* A page of cells from the notebook, without selection markers: *)
readUserNotebook0[ nbo_, info_, settings_, "all", offset_ ] := Enclose[
    Catch @ Module[ { cells, total, last, content, metadata },

        (* TODO: this reads cell information for every cell, which could be slow in very large notebooks *)
        cells = ConfirmMatch[ includedCellObjects @ Cells @ nbo, { ___CellObject }, "Cells" ];
        total = Length @ cells;

        If[ total === 0, Throw @ $emptyUserNotebookMessage ];
        If[ offset > total,
            Throw @ StringJoin[
                "The user's notebook has ", ToString @ total, " cells. Use an offset from 1 to ", ToString @ total, "."
            ]
        ];

        { content, last } = ConfirmMatch[
            withContextCellSyntax[
                nbo,
                readNotebookPage[
                    cells,
                    downScaledSettings @ settings,
                    offset,
                    Min[ total, offset + $notebookReaderPageSize - 1 ]
                ]
            ],
            { _String, _Integer },
            "Page"
        ];

        metadata = ConfirmBy[ getNotebookMetadataString[ nbo, info ], StringQ, "Metadata" ];

        TemplateApply[
            $notebookReaderPageTemplate,
            <|
                "First"            -> offset,
                "Last"             -> last,
                "Total"            -> total,
                "NotebookMetadata" -> metadata,
                "NotebookContent"  -> content,
                "Paging"           -> If[ last < total,
                                          "To read the next cells, use scope \"all\" with offset " <>
                                              ToString[ last + 1 ] <> ".",
                                          "This is the end of the notebook."
                                      ]
            |>
        ]
    ],
    throwInternalFailure
];

readUserNotebook0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*readNotebookPage*)
(* Gives { content, last } for the cells from first to at most last. The token budget is spent from the last cell
   backwards, so cells that don't fit are excised from the start of the page, and nothing in the content says so.
   When that happens, the page is read again without as many cells at its end, until nothing is excised. This way the
   page always starts at first and the next offset comes right after the cells that were shown.
   NOTE: each retry serializes the page again. If retries turn out to be slow in practice, the page size could be
   lowered, or pages could be sized by serializing one cell at a time. *)
readNotebookPage // beginDefinition;

readNotebookPage[ cells: { __CellObject }, settings_Association, first_Integer, last_Integer ] := Enclose[
    Module[ { content, excised },
        Block[
            {
                (* Each try starts from the same budget: *)
                $cellStringBudget = $cellStringBudget, $tokenBudget = $tokenBudget, $tokenPressure = $tokenPressure,
                $notebookInstructionsPrompt = False, $currentSelectionIndicator = None, $lastMessageList = None
            },
            content = ConfirmBy[
                getContextFromSelection0[
                    <| "Before" -> cells[[ first ;; last ]], "Selected" -> { }, "After" -> { } |>,
                    settings
                ],
                StringQ,
                "Content"
            ];
            (* makeChatMessages0 sets $lastMessageList: *)
            excised = ConfirmMatch[ excisedCellCount @ $lastMessageList, _Integer, "Excised" ]
        ];
        If[ excised > 0 && last > first,
            readNotebookPage[ cells, settings, first, Max[ first, last - excised ] ],
            { content, last }
        ]
    ],
    throwInternalFailure
];

readNotebookPage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*excisedCellCount*)
(* The number of cells excised from the start of a message list, which makeChatMessages0 combines into a leading
   "[n Cells Excised]" system message: *)
excisedCellCount // beginDefinition;

excisedCellCount[ { KeyValuePattern @ { "Role" -> "System", "Content" -> content_String }, ___ } ] := First[
    StringCases[
        content,
        StartOfString ~~ "[" ~~ n: DigitCharacter.. ~~ " Cells Excised]" ~~ EndOfString :> FromDigits @ n
    ],
    0
];

excisedCellCount[ _ ] := 0;

excisedCellCount // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
