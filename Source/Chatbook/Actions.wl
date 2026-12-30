(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Actions`" ];

(* TODO: these probably aren't needed as exported symbols since all hooks are going through ChatbookAction *)
`AskChat;
`AttachCodeButtons;
`AIAutoAssist;
`CopyChatObject;
`EvaluateChatInput;
`ExclusionToggle;
`OpenChatMenu;
`StopChat;
`WidgetSend;

Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"                ];
Needs[ "Wolfram`Chatbook`Common`"         ];
Needs[ "Wolfram`Chatbook`PersonaManager`" ];
Needs[ "Wolfram`Chatbook`ToolManager`"    ];

HoldComplete[
    System`GenerateLLMToolResponse,
    System`LLMToolRequest,
    System`LLMToolResponse
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*$ChatEvaluationCell*)
$ChatEvaluationCell = None;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ChatCellEvaluate*)
ChatCellEvaluate // ClearAll;

ChatCellEvaluate[ ] :=
    catchMine @ ChatCellEvaluate @ topParentCell @ EvaluationCell[ ];

ChatCellEvaluate[ cell_CellObject ] :=
    catchMine @ ChatCellEvaluate[ cell, parentNotebook @ cell ];

ChatCellEvaluate[ cell_CellObject, nbo_NotebookObject ] :=
    catchMine @ Block[ { cellPrint = cellPrintAfter @ cell },
        Replace[
            Reap[ EvaluateChatInput[ cell, nbo ], $chatObjectTag ],
            {
                { _, { { chat: HoldPattern[ _ChatObject ] } } } :> chat,
                ___ :> Null
            }
        ]
    ];

ChatCellEvaluate[ args___ ] :=
    catchMine @ throwFailure[ "InvalidArguments", ChatCellEvaluate, HoldForm @ ChatCellEvaluate @ args ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ChatbookAction*)
ChatbookAction // beginDefinition;

ChatbookAction[ name_String, args___ ] := catchMine @ LogChatTiming[
    chatbookAction[ name, args ],
    "ChatbookAction:" <> name
];

ChatbookAction // endExportedDefinition;


chatbookAction // beginDefinition;
chatbookAction[ "AccentIncludedCells"             , args___ ] := accentIncludedCells @ args;
chatbookAction[ "AIAutoAssist"                    , args___ ] := AIAutoAssist @ args;
chatbookAction[ "Ask"                             , args___ ] := AskChat @ args;
chatbookAction[ "AssistantMessageLabel"           , args___ ] := assistantMessageLabel @ args;
chatbookAction[ "AttachAssistantMessageButtons"   , args___ ] := attachAssistantMessageButtons @ args;
chatbookAction[ "AttachCodeButtons"               , args___ ] := AttachCodeButtons @ args;
chatbookAction[ "AttachWorkspaceChatInput"        , args___ ] := attachWorkspaceChatInput @ args;
chatbookAction[ "AutoApplyNotebookEdits"          , args___ ] := setEditApproval @ args;
chatbookAction[ "ChatDataQ"                       , args___ ] := chatDataQ @ args;
chatbookAction[ "CodeBlockButton"                 , args___ ] := codeBlockButtonAction @ args;
chatbookAction[ "CodeBlockTargetLabel"            , args___ ] := targetNotebookLabel @ args;
chatbookAction[ "CopyChatObject"                  , args___ ] := CopyChatObject @ args;
chatbookAction[ "CopyExplodedCells"               , args___ ] := CopyExplodedCells @ args;
chatbookAction[ "CopyImage"                       , args___ ] := copyImage @ args;
chatbookAction[ "CopyPlainText"                   , args___ ] := copyPlainText @ args;
chatbookAction[ "DisableAssistance"               , args___ ] := DisableAssistance @ args;
chatbookAction[ "EvaluateChatInput"               , args___ ] := EvaluateChatInput @ args;
chatbookAction[ "EvaluateSidebarChat"             , args___ ] := evaluateSidebarChat @ args;
chatbookAction[ "EvaluateWorkspaceChat"           , args___ ] := evaluateWorkspaceChat @ args;
chatbookAction[ "ExclusionToggle"                 , args___ ] := ExclusionToggle @ args;
chatbookAction[ "ExplodeDuplicate"                , args___ ] := ExplodeDuplicate @ args;
chatbookAction[ "ExplodeInPlace"                  , args___ ] := ExplodeInPlace @ args;
chatbookAction[ "InsertCodeBelow"                 , args___ ] := insertCodeBelow @ args;
chatbookAction[ "InsertInlineReference"           , args___ ] := InsertInlineReference @ args;
chatbookAction[ "MakeChatbarChatInputCellContent" , args___ ] := makeChatbarChatInputCellContent @ args;
chatbookAction[ "MakeSidebarChatDockedCell"       , args___ ] := makeSidebarChatDockedCell @ args;
chatbookAction[ "MakeSidebarChatInputCell"        , args___ ] := makeSidebarChatInputCell @ args;
chatbookAction[ "MakeSidebarChatScrollingCell"    , args___ ] := makeSidebarChatScrollingCell @ args;
chatbookAction[ "MakeWorkspaceChatDockedCell"     , args___ ] := makeWorkspaceChatDockedCell @ args;
chatbookAction[ "MoveToChatInputField"            , args___ ] := moveToChatInputField @ args;
chatbookAction[ "NotebookEdits"                   , args___ ] := notebookEditsAction @ args;
chatbookAction[ "OpenChatBlockSettings"           , args___ ] := OpenChatBlockSettings @ args;
chatbookAction[ "OpenChatMenu"                    , args___ ] := OpenChatMenu @ args;
chatbookAction[ "OpenPreferences"                 , args___ ] := openPreferencesPage @ args;
chatbookAction[ "PersonaManage"                   , args___ ] := PersonaManage @ args;
chatbookAction[ "RegenerateAssistantMessage"      , args___ ] := regenerateAssistantMessage @ args;
chatbookAction[ "RemoveCellAccents"               , args___ ] := removeCellAccents @ args;
chatbookAction[ "Send"                            , args___ ] := SendChat @ args;
chatbookAction[ "SendFeedback"                    , args___ ] := SendFeedback @ args;
chatbookAction[ "StopChat"                        , args___ ] := StopChat @ args;
chatbookAction[ "StopChatIn"                      , args___ ] := stopChatIn @ args;
chatbookAction[ "TabLeft"                         , args___ ] := TabLeft @ args;
chatbookAction[ "TabRight"                        , args___ ] := TabRight @ args;
chatbookAction[ "ToggleFormatting"                , args___ ] := ToggleFormatting @ args;
chatbookAction[ "ToolManage"                      , args___ ] := ToolManage @ args;
chatbookAction[ "UpdateDynamics"                  , args___ ] := updateDynamics @ args;
chatbookAction[ "UserMessageLabel"                , args___ ] := userMessageLabel @ args;
chatbookAction[ "WidgetSend"                      , args___ ] := WidgetSend @ args;
chatbookAction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*regenerateAssistantMessage*)
regenerateAssistantMessage // beginDefinition;

regenerateAssistantMessage[ chatOutput_CellObject, True(*sidebarCellQ_*) ] := Enclose[
    Catch @ Module[ { chatInputCell, sidebarCell, chatInputFieldCell },
        chatInputCell = PreviousCell[ chatOutput, CellStyle -> "NotebookAssistant`Sidebar`ChatInput" ];
        If[ ! MatchQ[ chatInputCell, _CellObject ], Throw @ Null ];

        sidebarCell = ConfirmMatch[ ParentCell @ ParentCell @ chatOutput, _CellObject, "SidebarCell" ];
        chatInputFieldCell = ConfirmMatch[ Last[ Cells[ sidebarCell, CellTags -> "SidebarChatInputCell" ], None ], _CellObject, "SidebarChatInputFieldCell" ];

        keepSelection[ chatOutput, FrontEnd`NotebookDelete @ chatOutput ];

        With[ { sbc = sidebarCell, cic = chatInputCell }, (* "Set" is HoldFirst so we must inject values *)
            FrontEndExecute[ {
                FrontEnd`SetValue @ FEPrivate`Set[ FrontEnd`CurrentValue[ sbc, { TaggingRules, "ChatEvaluationCell" } ], cic ], (* use TaggingRules to pass CellObject around *)
                FrontEnd`SetOptions[ chatInputFieldCell, CellTags -> { "SidebarChatInputCell", "RegenerateChatOutput" } ] (* backdoor to re-evaluation in side bar *)
            } ]
        ];
    ],
    throwInternalFailure
];

regenerateAssistantMessage[ chatOutput_CellObject, _ ] := Enclose[
    Catch @ Module[ { chatInput, nbo },
        chatInput = PreviousCell[ chatOutput, CellStyle -> "ChatInput" ];
        If[ ! MatchQ[ chatInput, _CellObject ], Throw @ Null ];
        nbo = ConfirmMatch[ parentNotebook @ chatInput, _NotebookObject, "Notebook" ];
        NotebookDelete @ chatOutput;
        SelectionMove[ chatInput, All, Cell, AutoScroll -> True ];
        FrontEndTokenExecute[ nbo, "EvaluateCells" ];
    ],
    throwInternalFailure
];

regenerateAssistantMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SendFeedback*)
SendFeedback // beginDefinition;

SendFeedback[ cellObject0_, positive: True|False ] := Enclose[
    Module[ { cellObject },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        ConfirmMatch[ sendFeedback[ cellObject, positive ], _NotebookObject, "SendFeedbackDialog" ]
    ],
    throwInternalFailure[ SendFeedback[ cellObject0, positive ], ## ] &
];

SendFeedback // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*copyImage*)
copyImage // beginDefinition;

copyImage[ cellObject0_ ] := Enclose[
    Module[ { cellObject, image },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        image      = ConfirmBy[ rasterize @ cellObject, image2DQ, "Image" ];
        CopyToClipboard @ image
    ],
    throwInternalFailure
];

copyImage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*copyPlainText*)
copyPlainText // beginDefinition;

copyPlainText[ cellObject0_ ] := Enclose[
    Module[ { cellObject, text },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        (* Links to long folded code would be no use outside of this session: *)
        text       = ConfirmBy[ Block[ { $maxInlineLength = Infinity }, CellToString @ cellObject ], StringQ, "String" ];
        CopyToClipboard @ text
    ],
    throwInternalFailure
];

copyPlainText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CopyExplodedCells*)
CopyExplodedCells // beginDefinition;

CopyExplodedCells[ cellObject0_ ] := Enclose[
    Module[ { cellObject, exploded },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        exploded   = ConfirmMatch[ explodeCell @ cellObject, { ___Cell }, "ExplodeCell" ];
        CopyToClipboard @ exploded
    ],
    throwInternalFailure
];

CopyExplodedCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ExplodeDuplicate*)
ExplodeDuplicate // beginDefinition;

ExplodeDuplicate[ cellObject0_ ] := Enclose[
    Module[ { cellObject, exploded, nbo },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        exploded   = ConfirmMatch[ explodeCell @ cellObject, { __Cell }, "ExplodeCell" ];
        SelectionMove[ cellObject, After, Cell, AutoScroll -> False ];
        nbo = ConfirmMatch[ parentNotebook @ cellObject, _NotebookObject, "ParentNotebook" ];
        ConfirmMatch[ NotebookWrite[ nbo, exploded ], Null, "NotebookWrite" ]
    ],
    throwInternalFailure
];

ExplodeDuplicate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ExplodeInPlace*)
ExplodeInPlace // beginDefinition;

ExplodeInPlace[ cellObject0_ ] := Enclose[
    Module[ { cellObject, exploded },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        exploded   = ConfirmMatch[ explodeCell @ cellObject, { __Cell }, "ExplodeCell" ];
        ConfirmMatch[ NotebookWrite[ cellObject, exploded ], Null, "NotebookWrite" ]
    ],
    throwInternalFailure
];

ExplodeInPlace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ToggleFormatting*)
ToggleFormatting // beginDefinition;

ToggleFormatting[ cellObject0_ ] := Enclose[
    Module[ { cellObject },
        cellObject = ConfirmMatch[ ensureChatOutputCell @ cellObject0, _CellObject, "CellObject" ];
        toggleFormatting @ cellObject
    ],
    throwInternalFailure
];

ToggleFormatting // endDefinition;

(* TODO: If the chat output is just a plain string with no markdown, toggling formatting is a no-op.
         Should this display a message dialog in this case explaining that there's nothing to toggle? *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toggleFormatting*)
toggleFormatting // beginDefinition;

toggleFormatting[ cellObject_CellObject ] := Enclose[
    Module[ { cell, toggled },
        cell = ConfirmMatch[ NotebookRead @ cellObject, _Cell, "NotebookRead" ];
        toggled = ConfirmMatch[ toggleFormatting0 @ cell, _Cell, "Toggled" ];
        ConfirmMatch[ NotebookWrite[ cellObject, toggled ], Null, "NotebookWrite" ]
    ],
    throwInternalFailure
];

toggleFormatting // endDefinition;


toggleFormatting0 // beginDefinition;
(* FIXME: define an "Unformatted" mix-in style (with different background) that's added/removed when toggling *)
(* Convert a plain string to formatted TextData, where work groups get the times in the cell's tagging rules (see
   makeReformattedCellTaggingRules in SendChat.wl): *)
toggleFormatting0[ cell: Cell[ content_String, rest___ ] ] :=
    Block[ { $workGroupDurations = cellWorkDurations @ cell },
        Cell[ TextData @ reformatTextData @ content, rest ]
    ];
(* Convert formatted TextData to a plain string, which has long folded code in full, since links don't outlast the session: *)
toggleFormatting0[ Cell[ content_TextData, rest___ ] ] :=
    Block[ { $maxInlineLength = Infinity }, Cell[ CellToString @ Cell[ content, "ChatOutput" ], rest ] ];
toggleFormatting0 // endDefinition;


cellWorkDurations // beginDefinition;
cellWorkDurations[ Cell[ __, TaggingRules -> rules: KeyValuePattern @ { }, ___ ] ] := cellWorkDurations @ Lookup[ rules, "WorkDurations" ];
cellWorkDurations[ durations_List ] := durations;
cellWorkDurations[ _ ] := { };
cellWorkDurations // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*DisableAssistance*)
DisableAssistance // beginDefinition;
DisableAssistance[ cell_ ] := disableAssistance @ ensureChatOutputCell @ cell;
DisableAssistance // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*disableAssistance*)
disableAssistance // beginDefinition;

disableAssistance[ cell_CellObject ] := (
    disableAssistance @ parentNotebook @ cell;
    NotebookDelete @ parentCell @ cell;
    NotebookDelete @ cell;
);

disableAssistance[ nbo_NotebookObject ] := (
    setCurrentValue[ nbo, { TaggingRules, "ChatNotebookSettings", "Assistance" }, False ]
);

disableAssistance // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*InsertInlineReference*)
InsertInlineReference // beginDefinition;

(* Inline cells inherit the chat input cell's key events, but in an inline cell these keys should just type: *)
InsertInlineReference[ type_, cell_CellObject? inlineCellQ ] :=
    NotebookWrite[ parentNotebook @ cell, $inlineReferenceKeys @ type ];

InsertInlineReference[ type_, cell_ ] :=
    insertInlineReference[ type, loadDefinitionNotebook @ ensureChatInputCell @ cell ];

InsertInlineReference // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$inlineReferenceKeys*)
(* The key that triggers each type of inline reference (see the "ChatInput" style's CellEventActions): *)
$inlineReferenceKeys = <|
    "PersonaTemplate"  -> "@",
    "FunctionTemplate" -> "!",
    "ModifierTemplate" -> "#",
    "WLTemplate"       -> "\\"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*inlineCellQ*)
(* Checking chatInputCellQ first (it's cached) avoids an extra front end call for the usual case: *)
inlineCellQ[ cell_CellObject ] :=
    ! chatInputCellQ @ cell && MatchQ[ Developer`CellInformation @ cell, KeyValuePattern[ "InlineCellPosition" -> _ ] ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*insertInlineReference*)
insertInlineReference // beginDefinition;

(* FIXME: these four are unused, need to remove relevant definitions *)
insertInlineReference[ "Persona"         , args___ ] := insertPersonaInputBox @ args;
insertInlineReference[ "TrailingFunction", args___ ] := insertTrailingFunctionInputBox @ args;
insertInlineReference[ "Function"        , args___ ] := insertFunctionInputBox @ args;
insertInlineReference[ "Modifier"        , args___ ] := insertModifierInputBox @ args;

insertInlineReference[ "PersonaTemplate" , args___ ] := insertPersonaTemplate @ args;
insertInlineReference[ "FunctionTemplate", args___ ] := insertFunctionTemplate @ args;
insertInlineReference[ "ModifierTemplate", args___ ] := insertModifierTemplate @ args;
insertInlineReference[ "WLTemplate"      , args___ ] := insertWLTemplate @ args;

insertInlineReference // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*loadDefinitionNotebook*)

(* TODO: hook up to other actions that might need this *)
loadDefinitionNotebook // beginDefinition;

loadDefinitionNotebook[ cell_ ] /; $definitionNotebookLoaded := cell;

loadDefinitionNotebook[ cell_CellObject? definitionNotebookCellQ ] :=
    With[ { nbo = parentNotebook @ cell },
        DefinitionNotebookClient`LoadDefinitionNotebook @ nbo;
        PromptResource`DefinitionNotebook`RescrapeLLMEvaluator @ nbo;
        $definitionNotebookLoaded = True;
        cell
    ];

loadDefinitionNotebook[ cell_ ] := cell;

loadDefinitionNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*definitionNotebookCellQ*)
definitionNotebookCellQ[ cell_CellObject ] := definitionNotebookCellQ[ cell ] =
    CurrentValue[ cell, { TaggingRules, "ResourceType" } ] === "Prompt";

definitionNotebookCellQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*PersonaManage*)
PersonaManage[ a___ ] := Enclose[
    ConfirmMatch[ CreatePersonaManagerDialog[ ], _NotebookObject, "createPersonaManagerDialog" ],
    throwInternalFailure[ PersonaManage @ a, ## ] &
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ToolManage*)
ToolManage[ a___ ] := Enclose[
    ConfirmMatch[ CreateLLMToolManagerDialog[ ], _NotebookObject, "CreateLLMToolManagerDialog" ],
    throwInternalFailure[ ToolManage @ a, ## ] &
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*TabLeft*)
TabLeft // beginDefinition;
TabLeft[ cell_ ] := rotateTabPage[ ensureChatOutputCell @ cell, -1 ];
TabLeft // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*TabRight*)
TabRight // beginDefinition;
TabRight[ cell_ ] := rotateTabPage[ ensureChatOutputCell @ cell, 1 ];
TabRight // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*rotateTabPage*)
rotateTabPage // beginDefinition;

rotateTabPage[ cell_CellObject, n_Integer ] := Enclose[
    Module[ { pageData, pageCount, currentPage, newPage, encoded, content },

        pageData    = ConfirmBy[ <| CurrentValue[ cell, { TaggingRules, "PageData" } ] |>, AssociationQ, "PageData" ];
        pageCount   = ConfirmBy[ pageData[ "PageCount"   ], IntegerQ, "PageCount"   ];
        currentPage = ConfirmBy[ pageData[ "CurrentPage" ], IntegerQ, "CurrentPage" ];
        newPage     = Mod[ currentPage + n, pageCount, 1 ];
        encoded     = ConfirmMatch[ pageData[ "Pages", newPage ], _String, "EncodedContent" ];
        content     = ConfirmMatch[ BinaryDeserialize @ BaseDecode @ encoded, TextData[ $$textData ] | KeyValuePattern[ { "Response" -> _ } ], "Content" ];

        If[ ! AssociationQ @ content, content = <| "Response" -> content |> ];

        (* "Copy ChatObject" and feedback use the chat data of the page that's shown, or none if the page has no ID: *)
        setCurrentValue[ cell, { TaggingRules, "ChatDataID" }, Lookup[ content, "ChatDataID", Inherited ] ];
        writePageContent[ cell, newPage, content[ "Response" ] ]
    ],
    throwInternalFailure[ rotateTabPage[ cell, n ], ## ] &
];

rotateTabPage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writePageContent*)
writePageContent // beginDefinition;

writePageContent[ cell_CellObject, newPage_Integer, content: TextData[ $$textData ] ] /; $cloudNotebooks := (
    setCurrentValue[ cell, { TaggingRules, "PageData", "CurrentPage" }, newPage ];
    setCurrentValue[ cell, TaggingRules, GeneralUtilities`ToAssociations @ CurrentValue[ cell, TaggingRules ] ];
    NotebookWrite[ cell, ReplacePart[ NotebookRead @ cell, 1 -> content ] ];
)

writePageContent[ cell_CellObject, newPage_Integer, content: TextData[ $$textData ] ] := (
    SelectionMove[ cell, All, CellContents, AutoScroll -> False ];
    NotebookWrite[ parentNotebook @ cell, content, None, AutoScroll -> False ];
    SelectionMove[ cell, After, Cell, AutoScroll -> False ];
    setCurrentValue[ cell, { TaggingRules, "PageData", "CurrentPage" }, newPage ];
    SetOptions[ cell, CellAutoOverwrite -> True, GeneratedCell -> True ]
);

writePageContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*EvaluateChatInput*)
EvaluateChatInput // beginDefinition;

EvaluateChatInput[ ___ ] /; $playerFrontEnd := Null;

EvaluateChatInput[ ] := EvaluateChatInput @ rootEvaluationCell[ ];

EvaluateChatInput[ evalCell_CellObject? chatInputCellQ ] :=
    If[ chatExcludedQ @ evalCell,
        Null,
        EvaluateChatInput[ evalCell, parentNotebook @ evalCell ]
    ];

EvaluateChatInput[ source: _CellObject | $Failed ] :=
    With[ { evalCell = rootEvaluationCell @ source },
        EvaluateChatInput @ evalCell /; chatInputCellQ @ evalCell
    ];

EvaluateChatInput[ evalCell_CellObject, nbo_NotebookObject ] :=
    withChatState @ EvaluateChatInput[ evalCell, nbo, resolveAutoSettings @ currentChatSettings @ evalCell ];

EvaluateChatInput[ evalCell_CellObject, nbo_NotebookObject, settings_Association? AssociationQ ] :=
    withChatStateAndFEObjects[
        { evalCell, nbo },
        setServiceCaller @ Block[ { $AutomaticAssistance = False, $aborted = False, $chatEvents = newChatEvents[ ] },
            $lastCellObject     = None;
            $lastChatString     = None;
            $lastMessages       = None;
            $lastOutputData     = <| |>;
            $nextTaskEvaluation = None;
            $enableLLMServices  = settings[ "EnableLLMServices" ];
            (* clearMinimizedChats @ nbo; *) (* this occurs within sendChat when determining $selectedChatCells *)

            (* Send chat while listening for an abort. Then the user sees the edits that the notebook tools made in this
               turn, if any, however the turn ended (also by a throw: out of tool responses, a failed request): *)
            CheckAbort[
                WithCleanup[
                    undoTurnEdits @ evalCell;
                    sendChat[ evalCell, nbo, resolveAppContainer[ evalCell, nbo ], settings ] // LogChatTiming[ "SendChat" ];
                    waitForLastTask @ settings,
                    showChatEdits[ ]
                ]
                ,
                (* The user has issued an abort: *)
                $aborted = True;
                (* Clean up the current chat evaluation: *)
                With[ { cell = $lastCellObject },
                    If[ MatchQ[ cell, _CellObject ],
                        StopChat @ cell,
                        removeTask @ $lastTask
                    ]
                ]
            ];

            If[ ListQ @ $lastMessages && StringQ @ $lastChatString,
                With[
                    {
                        chat = constructChatObject @ mergeToolCallMessages @ Append[
                            $lastMessages,
                            (* The data of the output cell is kept for restoring the chat (see addOutputCellData): *)
                            <| "Role" -> "Assistant", "Content" -> $lastChatString, $lastOutputData |>
                        ] // LogChatTiming[ "ConstructChatObject" ]
                    },
                    If[ TrueQ @ settings[ "AutoSaveConversations" ],
                        SaveChat[ nbo, chat, settings, "AutoSaveOnly" -> True ]
                    ];
                    applyChatPost[ chat, settings, nbo, $aborted ]
                ],
                applyChatPost[ None, settings, nbo, $aborted ];
                Null
            ];
        ]
    ];

EvaluateChatInput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*applyChatPost*)
applyChatPost // beginDefinition;

applyChatPost[ chat_, settings_, nbo_, aborted: True|False ] := (
    If[ aborted,
        applyHandlerFunction[ settings, "ChatAbort", <| "ChatObject" -> chat, "NotebookObject" -> nbo |> ],
        applyHandlerFunction[ settings, "ChatPost" , <| "ChatObject" -> chat, "NotebookObject" -> nbo |> ]
    ];
    Sow[ chat, $chatObjectTag ]
);

applyChatPost // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatInputCellQ*)
chatInputCellQ[ cell_CellObject ] := chatInputCellQ[ cell ] = chatInputCellQ[ cell, Developer`CellInformation @ cell ];
chatInputCellQ[ cell_, KeyValuePattern[ "Style" -> $$chatInputStyle ] ] := True;
chatInputCellQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ensureChatInputCell*)
ensureChatInputCell // beginDefinition;

ensureChatInputCell[ cell_CellObject? chatInputCellQ ] :=
    ensureChatInputCell[ cell ] = cell;

ensureChatInputCell[ cell_ ] :=
    ensureChatInputCell[ cell, rootEvaluationCell @ cell ];

ensureChatInputCell[ cell_CellObject, new_CellObject? chatInputCellQ ] :=
    ensureChatInputCell[ cell ] = ensureChatInputCell[ new ] = new;

ensureChatInputCell[ cell_, new_CellObject? chatInputCellQ ] :=
    ensureChatInputCell[ new ] = new;

ensureChatInputCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatOutputCellQ*)
chatOutputCellQ[ cell_CellObject ] := chatOutputCellQ[ cell ] =
    chatOutputCellQ[ cell, Developer`CellInformation @ cell ];

chatOutputCellQ[ cell_, KeyValuePattern[ "Style" -> $$chatOutputStyle ] ] :=
    True;

chatOutputCellQ[ cell_CellObject, KeyValuePattern[ "Style" -> "Output" ] ] /; $cloudNotebooks :=
    MatchQ[ CurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "CellObject" } ], _CellObject ];

chatOutputCellQ[ ___ ] :=
    False;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ensureChatOutputCell*)
ensureChatOutputCell // beginDefinition;

ensureChatOutputCell[ cell_CellObject? chatOutputCellQ ] :=
    ensureChatOutputCell[ cell ] = cell;

ensureChatOutputCell[ cell_ ] :=
    ensureChatOutputCell[ cell, topParentCell @ cell ];

ensureChatOutputCell[ cell_CellObject, new_CellObject? chatOutputCellQ ] :=
    ensureChatOutputCell[ cell ] = ensureChatOutputCell[ new ] = new;

ensureChatOutputCell[ cell_, new_CellObject? chatOutputCellQ ] :=
    ensureChatOutputCell[ new ] = new;

ensureChatOutputCell[ cell_, new_CellObject? chatInputCellQ ] :=
    ensureChatOutputCell[ cell, nextChatOutput @ new ];

ensureChatOutputCell[ cell_, None ] :=
    None;

ensureChatOutputCell[ _, _ ] :=
    None;

ensureChatOutputCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*waitForLastTask*)
waitForLastTask // beginDefinition;

waitForLastTask[ settings_Association ] :=
    Module[ { timeConstraint },
        timeConstraint = settings[ "TimeConstraint" ];
        If[ TrueQ @ Positive @ timeConstraint,
            TimeConstrained[ waitForLastTask @ $lastTask, timeConstraint, StopChat[ ] ],
            waitForLastTask @ $lastTask
        ]
    ];

waitForLastTask[ $Canceled ] := $Canceled;

waitForLastTask[ None ] :=
    While[ MatchQ[ $nextTaskEvaluation, _Hold ],
           runNextTask @ $nextTaskEvaluation
    ];

waitForLastTask[ task_TaskObject ] := LogChatTiming[
    If[ ListQ @ $chatEvents, runChatEvents @ task, TaskWait @ task ];
    runNextTask[ ];
    If[ $lastTask =!= task, waitForLastTask @ $lastTask ],
    "WaitForLastTask"
];

waitForLastTask[ HoldPattern[ $lastTask ] ] := Null;

waitForLastTask // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*newChatEvents*)

(* The queue for the events of a chat's requests (see queueChatEvents), or None if they aren't queued. An evaluation that
   waits for its chat makes one: *)
$chatEvents = None;

newChatEvents // beginDefinition;
newChatEvents[ ] := If[ $cloudNotebooks, None, { } ];
newChatEvents // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*runChatEvents*)

(* Waits for the task of a chat request like TaskWait, and evaluates the events that its handlers queue. The handler for
   the end of the response has always run when the task isn't running anymore. If the chat is evaluated by an
   asynchronous task itself, the handlers only run if that yields: *)
runChatEvents // beginDefinition;
runChatEvents[ task_TaskObject ] := (
    While[ taskRunningQ @ task, runChatEvents[ ]; Internal`YieldAsynchronousTask[ ]; Pause[ $chatEventInterval ] ];
    runChatEvents[ ]
);
runChatEvents[ ] := While[ MatchQ[ $chatEvents, { __ } ], ReleaseHold @ takeChatEvent[ ] ];
runChatEvents // endDefinition;

$chatEventInterval = 0.005;

(* A handler could add an event between the two steps without PreemptProtect: *)
takeChatEvent // beginDefinition;
takeChatEvent[ ] := PreemptProtect @ Replace[ $chatEvents, { { e_, rest___ } :> ($chatEvents = { rest }; e), _ -> Null } ];
takeChatEvent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*runNextTask*)
runNextTask // beginDefinition;
runNextTask[ ] := runNextTask @ $nextTaskEvaluation;
(* After a stop, StopChat has written the output cell, so a response that finished just before the stop isn't
   processed further (e.g. a tool call in it isn't evaluated): *)
runNextTask[ Hold[ eval_ ] ] := ($nextTaskEvaluation = None; If[ ! chatStopRequestedQ[ ], eval ]);
runNextTask[ None ] := Null;
runNextTask // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AIAutoAssist*)
AIAutoAssist // beginDefinition;

AIAutoAssist[ cell_ ] /; $cloudNotebooks := Null;

AIAutoAssist[ cell_CellObject ] :=
    Block[ { $inEpilog = True },
        With[ { root = checkEvaluationCell @ cell },
            AIAutoAssist[ root, parentNotebook @ root ]
        ]
    ];

(* This runs after every input evaluation, so avoid entering the chat state and fully resolving settings unless
   assistance could be enabled: *)
AIAutoAssist[ cell_CellObject, _NotebookObject ] /; ! autoAssistPossibleQ @ currentChatSettings @ cell := Null;

AIAutoAssist[ cell_CellObject, nbo_NotebookObject ] := withChatState @
    Module[ { settings },
        settings = resolveAutoSettings @ currentChatSettings @ cell;
        If[ autoAssistQ @ settings,
            Block[ { $AutomaticAssistance = True },
                needsBasePrompt[ "AutoAssistant" ];
                SendChat[ cell, parentNotebook @ cell, settings ]
            ],
            Null
        ]
    ];

AIAutoAssist // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*autoAssistQ*)
autoAssistQ // beginDefinition;

autoAssistQ[ settings_Association ] :=
    TrueQ @ settings[ "Assistance" ];

autoAssistQ[ cell_CellObject, nbo_NotebookObject ] :=
    autoAssistQ @ cell;

autoAssistQ[ cell_CellObject ] := And[
    (* Don't run auto-assist for cells that already have a chat evaluation function defined (e.g. ChatInput) *)
    FreeQ[ CurrentValue[ cell, CellEvaluationFunction ], "Wolfram`Chatbook`ChatbookAction"|ChatbookAction ],
    (* TODO: If value is Automatic, then there could be a one-time dialog asking for approval to run auto-assistance.
             For now, only run assistance if setting is explicitly true *)
    TrueQ @ currentChatSettings[ cell, "Assistance" ]
];

(* Determine if auto assistance is enabled generally within a FE or Notebook. *)
autoAssistQ[ target: _FrontEndObject | $FrontEndSession | _NotebookObject ] :=
    TrueQ @ currentChatSettings[ target, "Assistance" ];

autoAssistQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*StopChat*)
StopChat // beginDefinition;

(* Stop buttons call this as a preemptive evaluation, which sees the state of a chat that is still evaluating (the
   chat's time limit in waitForLastTask also calls it from there). That chat might not have an output cell or a
   submitted request yet, so it also needs to be told to stop (#1707, #1708): *)
StopChat[ ] :=
    stopEvaluatingChat[ ] /; TrueQ @ $chatState;

StopChat[ ] :=
    With[ { cell = $lastCellObject },
        StopChat @ cell /; chatOutputCellQ @ cell
    ];

StopChat[ ] :=
    With[ { cell = $ChatEvaluationCell },
        StopChat @ cell /; chatInputCellQ @ cell
    ];

StopChat[ ] :=
    StopChat @ rootEvaluationCell[ ];

(* A chat output cell can be nested in other cells (e.g. in the sidebar), so it's stopped itself, not its parent: *)
StopChat[ cell_CellObject ] /; ! chatOutputCellQ @ cell :=
    With[ { parent = parentCell @ cell },
        StopChat @ parent /; MatchQ[ parent, Except[ cell, _CellObject ] ]
    ];

StopChat[ cell0_CellObject ] := Enclose[
    Catch @ Module[ { finish, cell, settings, container, content },
        finish = Function[ $ChatEvaluationCell = None; removeTask @ $lastTask; Throw @ Null ];
        cell = ConfirmMatch[ ensureChatOutputCell @ cell0, _CellObject|None, "ParentCell" ];
        If[ cell === None, finish[ ] ];
        (* The output cell of the chat that is evaluating (e.g. from the stop button in its dingbat, which only cloud
           notebooks show) stops the chat: *)
        If[ TrueQ @ $chatState && cell === $lastCellObject, requestChatStop[ ] ];
        settings = ConfirmMatch[ currentChatSettings @ cell, _Association|_Missing, "ChatNotebookSettings" ];
        If[ MissingQ @ settings, finish[ ] ];
        removeTask @ Lookup[ settings, "Task", None ];
        container = ConfirmMatch[ Lookup[ settings, "Container", None ], _Association|_Symbol, "Container" ];
        If[ MatchQ[ container, _Symbol ], finish[ ] ];
        content = ConfirmMatch[ Lookup[ container, "FullContent" ], _String|$$progressIndicator, "Content" ];
        settings = Lookup[ $chatOutputSettings, container[ "UUID" ], settings ];
        FinishDynamic[ ];
        (* As at the end of a response, work groups get their times, and what was opened while it streamed stays open: *)
        Block[ { createFETask = # & }, writeReformattedCell[ settings, container, cell ] ]
    ],
    throwInternalFailure
];

StopChat[ None ] :=
    removeTask @ $lastTask;

StopChat[ $Failed ] :=
    With[ { cell = rootEvaluationCell[ ] },
        If[ MatchQ[ cell, _CellObject ], StopChat @ cell ]
    ];

StopChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*stopChatIn*)
stopChatIn // beginDefinition;

(* The stop buttons of the assistant window and the sidebar only stop a chat that is evaluating in their own container,
   in case another chat started after the button was drawn. The no-argument StopChat also stops a chat that has no
   output cell yet: *)
stopChatIn[ container_ ] := If[ TrueQ @ chatEvaluatingInQ @ container, StopChat[ ] ];

stopChatIn // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatEvaluatingInQ*)
chatEvaluatingInQ // beginDefinition;

(* True if the chat that is evaluating ($ChatEvaluationCell) is in the given container: a notebook (the assistant
   window, whose chat cells are top-level cells) or a cell that contains the chat's cell (the sidebar). The send/stop
   buttons call this from a Dynamic that only tracks $ChatEvaluationCell, so the front end calls below only run when
   a chat starts or ends: *)
chatEvaluatingInQ[ container_ ] := chatEvaluatingInQ[ container, $ChatEvaluationCell ];

chatEvaluatingInQ[ nbo_NotebookObject, cell_CellObject ] := parentNotebook @ cell === nbo;

chatEvaluatingInQ[ container_CellObject, cell_CellObject ] :=
    MemberQ[ NestWhileList[ parentCell, cell, MatchQ[ _CellObject ], 1, 10 ], container ];

chatEvaluatingInQ[ _, _ ] := False;

chatEvaluatingInQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*stopEvaluatingChat*)
stopEvaluatingChat // beginDefinition;

(* The chat is only stopped once: *)
stopEvaluatingChat[ ] :=
    Null /; TrueQ @ $chatStopRequested;

stopEvaluatingChat[ ] := (
    requestChatStop[ ];
    (* sendChat stops the output cell itself if the chat was stopped before the cell was in $lastCellObject: *)
    With[ { cell = $lastCellObject }, If[ chatOutputCellQ @ cell, StopChat @ cell ] ]
);

stopEvaluatingChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*requestChatStop*)
requestChatStop // beginDefinition;

requestChatStop[ ] := (
    (* The chat checks this while it evaluates, so that it ends without submitting its request or a tool response: *)
    $chatStopRequested = True;
    (* The chat's evaluation still finishes the step it's in (e.g. a tool evaluation, or the prompt generators, whose
       waits with a time limit end early), so it can keep running for a moment after the send button reappears: *)
    $ChatEvaluationCell = None;
    removeTask @ $lastTask
);

requestChatStop // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*nextChatOutput*)
nextChatOutput // beginDefinition;
nextChatOutput[ cell_CellObject? chatOutputCellQ ] := cell;
nextChatOutput[ cell_CellObject ] /; $cloudNotebooks := cloudNextChatOutput @ cell;
nextChatOutput[ cell_CellObject ] := NextCell[ cell, CellStyle -> "ChatOutput" | "NotebookAssistant`Sidebar`ChatOutput" ];
nextChatOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudNextChatOutput*)
cloudNextChatOutput // beginDefinition;
cloudNextChatOutput[ cell_CellObject ] := cloudNextChatOutput[ cell, parentNotebook @ cell ];
cloudNextChatOutput[ cell_CellObject, nbo_NotebookObject ] := cloudNextChatOutput[ cell, Cells @ nbo ];
cloudNextChatOutput[ cell_, { ___, cell_, cells___CellObject } ] := SelectFirst[ { cells }, chatOutputCellQ, None ];
cloudNextChatOutput[ cell_, _ ] := None;
cloudNextChatOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*removeTask*)
removeTask // beginDefinition;
(* The events that a stopped or failed chat hasn't processed yet are dropped (see runChatEvents): *)
removeTask[ task_TaskObject ] := (
    If[ task === $lastTask && ListQ @ $chatEvents, $chatEvents = { } ];
    Quiet[ TaskRemove @ task, TaskRemove::timnf ]
);
removeTask[ _Symbol ] := Null; (* undefined Module symbol -- task hasn't been created yet *)
removeTask[ _Failure ] := Null; (* the request failed, so there is no task *)
removeTask // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CopyChatObject*)
CopyChatObject // beginDefinition;

CopyChatObject[ cell0_ ] := Enclose[
    Module[ { cell, chatData, messages, chatObject },

        Quiet[ PacletInstall[ "Wolfram/LLMFunctions" ]; Needs[ "Wolfram`LLMFunctions`" -> None ] ];
        cell = ConfirmMatch[ ensureChatOutputCell @ cell0, _CellObject, "CellObject" ];

        chatData   = ConfirmBy[ getChatData @ cell, AssociationQ, "ChatData" ];
        messages   = ConfirmMatch[ chatData[ "Data", "Messages" ], { __Association? AssociationQ }, "Messages" ];
        chatObject = Confirm[ constructChatObject @ messages, "ChatObject" ];

        CopyToClipboard @ chatObject
    ],
    throwInternalFailure
];

CopyChatObject // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*constructChatObject*)
constructChatObject // beginDefinition;

constructChatObject[ messages_List ] :=
    constructChatObject0 @ messages;

constructChatObject // endDefinition;


constructChatObject0 // beginDefinition;

constructChatObject0[ messages_List ] :=
    With[ { chat = Quiet[ chatObject @ standardizeMessageKeys @ messages, ChatObject::bdprompt ] },
        chat /; MatchQ[ chat, _chatObject ]
    ];

constructChatObject0[ messages_List ] :=
    Dataset[ KeyMap[ Capitalize ] /@ messages ];

constructChatObject0 // endDefinition;

chatObject := chatObject = Symbol[ "System`ChatObject" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*revertMultimodalContent*)
revertMultimodalContent // beginDefinition;

revertMultimodalContent[ messages_List ] :=
    revertMultimodalContent /@ messages;

revertMultimodalContent[ as: KeyValuePattern[ "Content" -> content_List ] ] := <|
    as,
    "Content" -> StringJoin @ Cases[
        content,
        s_String | KeyValuePattern @ { "Type" -> "Text", "Data" -> s_String } :> s
    ]
|>;

revertMultimodalContent[ as: KeyValuePattern[ "Content" -> content_Association ] ] :=
    revertMultimodalContent[ <| as, "Content" -> { content } |> ];

revertMultimodalContent[ as: KeyValuePattern[ "Content" -> _String ] ] :=
    as;

revertMultimodalContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*standardizeMessageKeys*)
standardizeMessageKeys // beginDefinition;
standardizeMessageKeys[ message_Association ] := standardizeMessageKeys0 @ KeyMap[ Capitalize, message ];
standardizeMessageKeys[ messages_List ] := standardizeMessageKeys /@ messages;
standardizeMessageKeys // endDefinition;


standardizeMessageKeys0 // beginDefinition;

standardizeMessageKeys0[ message: KeyValuePattern[ "Role" -> role_String ] ] :=
    Insert[ message, "Role" -> Capitalize @ role, Key[ "Role" ] ];

standardizeMessageKeys0[ message_Association ] :=
    message;

standardizeMessageKeys0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*OpenChatBlockSettings*)
OpenChatBlockSettings // beginDefinition;
OpenChatBlockSettings[ cell_CellObject ] := OpenChatMenu[ "ChatSection", cell ];
OpenChatBlockSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*OpenChatMenu*)
OpenChatMenu // beginDefinition;
OpenChatMenu[ "AssistantOutput", cell_CellObject ] := openChatOutputMenu @ cell;
OpenChatMenu[ "ChatOutput"     , cell_CellObject ] := openChatOutputMenu @ cell;
OpenChatMenu[ "ChatSection"    , cell_CellObject ] := openChatSectionDialog @ cell;
OpenChatMenu // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*openChatOutputMenu*)
openChatOutputMenu // beginDefinition;

openChatOutputMenu[ cell_CellObject ] :=
    With[ { outputCell = parentCell @ cell },
        AttachCell[
            outputCell,
            RawBoxes @ TemplateBox[ { }, If[ chatDataQ @ outputCell, "ChatOutputMenu", "ChatOutputMenuNoChatObject" ] ],
            { Right, Top },
            Offset[ { -7, -7 }, { 0, 0 } ],
            { Right, Top },
            RemovalConditions -> { "EvaluatorQuit", "MouseClickOutside" }
        ]
    ];

openChatOutputMenu // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*openChatSectionDialog*)
openChatSectionDialog // beginDefinition;
openChatSectionDialog[ cell0_CellObject ] := createChatContextDialog @ cell0;
openChatSectionDialog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createChatContextDialog*)
createChatContextDialog // beginDefinition;

createChatContextDialog[ cell_CellObject ] := NotebookPut @
    Notebook[ Flatten @
        {
            Cell[
                TextData[{
                    Cell @ BoxData @ ToBoxes @ chatbookIcon["ChatBlockSettingsDialogIcon", False],
                    "  ",
                    "Chat Context Settings" } ], (* FIXME:TR *)
                "DialogHeader" ],
            Cell[ "", "DialogDelimiter" ],
            chatContextDialogChatContextPreprompt @ CurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "ChatContextPreprompt" } ],
            chatContextDialogCellToMessageFunction @ CurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "CellToMessageFunction" } ],
            chatContextDialogChatPost @ CurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "ChatPost" } ],
            Cell[ "", "DialogDelimiter", CellMargins -> { { Inherited, Inherited }, { Inherited, 20 } } ],
            Cell[
                BoxData @ ToBoxes @
                    ChoiceButtons[
                        {
                            NotebookTools`Mousedown[
                                Framed[ Style[ tr @ "OKButton", "DialogTextBasic" ], BaseStyle -> { "ButtonRed1Normal",  LineBreakWithin -> False } ],
                                Framed[ Style[ tr @ "OKButton", "DialogTextBasic" ], BaseStyle -> { "ButtonRed1Hover",   LineBreakWithin -> False } ],
                                Framed[ Style[ tr @ "OKButton", "DialogTextBasic" ], BaseStyle -> { "ButtonRed1Pressed", LineBreakWithin -> False } ]
                            ],
                            NotebookTools`Mousedown[
                                Framed[ Style[ tr @ "CancelButton", "DialogTextBasic" ], BaseStyle -> { "ButtonGray1Normal",  LineBreakWithin -> False } ],
                                Framed[ Style[ tr @ "CancelButton", "DialogTextBasic" ], BaseStyle -> { "ButtonGray1Hover",   LineBreakWithin -> False } ],
                                Framed[ Style[ tr @ "CancelButton", "DialogTextBasic" ], BaseStyle -> { "ButtonGray1Pressed", LineBreakWithin -> False } ]
                            ]
                        },
                        {
                            DialogReturn @ setChatSectionSettings[ cell, scrapeChatContextDialog @ EvaluationNotebook[ ] ],
                            DialogReturn @ $Canceled
                        },
                        {
                            {
                                Appearance -> FrontEndResource[ "FEExpressions", "DefaultSuppressMouseDownNinePatchAppearance" ],
                                ImageSize  -> Automatic,
                                Method     -> "Queued"
                            },
                            {
                                Appearance -> FrontEndResource[ "FEExpressions", "CancelSuppressMouseDownNinePatchAppearance" ],
                                ImageSize -> Automatic
                            },
                            (* ButtonBox options *)
                            ImageMargins -> { { 2, 2 }, { 10, 0 } } (* bug in WindowSize -> All cuts off the bottom cell margin, so put it in the button instead *)
                        }
                    ],
                "DialogFooter",
                TextAlignment -> Right
            ]
        },
        StyleDefinitions -> "Dialog.nb",
        Saveable         -> False,
        WindowSize       -> { 500, All }
    ];

createChatContextDialog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatContextDialogChatContextPreprompt*)
chatContextDialogChatContextPreprompt // beginDefinition;

chatContextDialogChatContextPreprompt[ existingSetting_ ] := {
    chatContextDialogInputHeader[ trRaw @ "ChatContextDialogSystemPromptText", trRaw @ "ChatContextDialogDescription" ],
    Cell[ BoxData @ ToBoxes @
        DynamicModule[
            {
                fieldContent,
                defaultString = StringJoin[
                    "You are a helpful Wolfram Language programming assistant. ",
                    "Your job is to offer Wolfram Language code suggestions based on previous inputs and offer code suggestions to fix errors." ]
            },
            DynamicWrapper[
                InputField[
                    Dynamic @ fieldContent,
                    String,
                    BaseStyle         -> { "DialogText", FontColor -> ThemeColor[ "Foreground" ] },
                    ContinuousAction  -> False,
                    FrameMargins      -> 4,
                    ImageSize         -> Scaled[ 1 ],
                    ReturnEntersInput -> False,
                    TrapEnterKey      -> True
                ],
                If[fieldContent =!= defaultString,
                    CurrentValue[ FrontEnd`EvaluationCell[ ], TaggingRules ] = { "ChatContextPreprompt" -> fieldContent, "NonDefault" -> True }],
                TrackedSymbols :> { fieldContent }
            ],
            Initialization :> (
                If[ StringQ @ existingSetting,
                    CurrentValue[ FrontEnd`EvaluationCell[ ], TaggingRules ] = { "ChatContextPreprompt" -> (fieldContent = existingSetting), "NonDefault" -> True }
                    ,
                    CurrentValue[ FrontEnd`EvaluationCell[ ], TaggingRules ] = { "ChatContextPreprompt" -> (fieldContent = defaultString), "NonDefault" -> False }
                ])
        ],
        "DialogBody", "InputTextActive",
        CellMargins    -> { { Inherited, Inherited }, { 0, 0 } },
        CellTags       -> "Input"
    ]
}

chatContextDialogChatContextPreprompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatContextDialogInputFormCell*)
chatContextDialogInputFormCell // beginDefinition;

chatContextDialogInputFormCell[ existingSetting_, tag_String ] :=
    Cell[ BoxData @ ToBoxes @
        DynamicModule[ { fieldContent, defaultExpr = Hold[ #& ] },
            DynamicWrapper[
                InputField[
                    Dynamic @ fieldContent,
                    Hold[Expression], (* Can't be ContinuousAction -> True *)
                    BaseStyle         -> {"Input", FormatType -> StandardForm, FontColor -> ThemeColor[ "Foreground" ], ShowSyntaxStyles -> True},
                    FrameMargins      -> 4,
                    ImageSize         -> Scaled[ 1 ],
                    ReturnEntersInput -> False,
                    TrapEnterKey      -> True
                ]
                ,
                If[ fieldContent =!= defaultExpr,
                    CurrentValue[ FrontEnd`EvaluationCell[ ], TaggingRules ] = {
                        tag          -> Replace[ fieldContent, { Hold[ f_Function ] :> f, Hold[ else_ ] :> Function[ else[#] ] } ],
                        "NonDefault" -> True } ]
                ,
                TrackedSymbols :> { fieldContent }
            ],
            Initialization :> With[
                {
                    updatedSetting = Replace[
                        existingSetting,
                        {
                            Inherited -> Function[ # ],
                            Hold[ f_Function ] :> f,
                            expr:Except[ _Function ] :> Function[ expr[ # ] ] } ]
                },
                CurrentValue[ FrontEnd`EvaluationCell[ ], TaggingRules ] = { tag -> updatedSetting, "NonDefault" -> (Hold[ updatedSetting ] =!= defaultExpr) };
                fieldContent = Hold @ updatedSetting
            ]
        ],
        "DialogBody",
        CellMargins -> { { Inherited, Inherited }, { 0, 0 } },
        CellTags    -> "Input"
    ]

chatContextDialogInputFormCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatContextDialogCellToMessageFunction*)
chatContextDialogCellToMessageFunction // beginDefinition;

chatContextDialogCellToMessageFunction[ existingSetting_ ] := {
    chatContextDialogInputHeader[ trRaw @ "ChatContextDialogCellProcessingFunction", trRaw @ "ChatContextDialogDescription" ],
    chatContextDialogInputFormCell[ existingSetting, "CellToMessageFunction" ]
}

chatContextDialogCellToMessageFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatContextDialogChatPost*)
chatContextDialogChatPost // beginDefinition;

chatContextDialogChatPost[ existingSetting_ ] := {
    chatContextDialogInputHeader[ trRaw @ "ChatContextDialogCellPostEvaluationFunction", trRaw @ "ChatContextDialogDescription" ],
    chatContextDialogInputFormCell[ existingSetting, "ChatPost" ]
}

chatContextDialogChatPost // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatContextDialogInputHeader*)
chatContextDialogInputHeader // beginDefinition;

chatContextDialogInputHeader[ text_, tooltip_ ] :=
Cell[
    TextData[ { text, " ", Cell @ BoxData @ ToBoxes @ fancyTooltip[ chatbookIcon[ "MoreInfoIcon", False ], tooltip ] } ],
    "DialogHeader",
    CellMargins -> { { Inherited, Inherited }, { 4, Inherited } },
    FontSize    -> 16
]

chatContextDialogInputHeader // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setChatSectionSettings*)
setChatSectionSettings // beginDefinition;

setChatSectionSettings[ cell_CellObject, settings_Association ] :=
    Module[ { cellSettings, nbSettings, newSettings },
        KeyValueMap[ Function[ setCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", #1 }, #2 ] ], settings ];

        (* The rest of this is a workaround for bug 435058 *)
        cellSettings = CurrentValue[ cell, { TaggingRules, "ChatNotebookSettings" } ];
        nbSettings   = CurrentValue[ parentNotebook @ cell, { TaggingRules, "ChatNotebookSettings" } ];
        newSettings  = Complement[ cellSettings, nbSettings ];
        setCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings" }, newSettings ];
    ];

setChatSectionSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*scrapeChatContextDialog*)
scrapeChatContextDialog // beginDefinition;

scrapeChatContextDialog[ nbo_NotebookObject ] :=
    Association @ Join[
        Map[
            KeyDrop[ "NonDefault" ],
            Select[
                CurrentValue[ Cells[ nbo, CellTags -> "Input" ], TaggingRules ],
                Lookup[ #, "NonDefault", False, TrueQ ]&
            ]
        ]
    ];

scrapeChatContextDialog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AttachCodeButtons*)
AttachCodeButtons // beginDefinition;

AttachCodeButtons[ Dynamic[ attached_ ], cell_CellObject? chatCodeBlockQ, string_, lang_ ] :=
    attached = AttachCell[
        cell,
        floatingButtonGrid[ attached, cell, lang ],
        { Left, Bottom },
        Offset[ { 0, 0 }, Automatic ],
        { Left, Bottom }, (* attaches to ChatCodeBlockTemplate's bottom ImageMargins, not the cell content *)
        RemovalConditions -> { }
    ];

AttachCodeButtons[ attached_, cell_CellObject, string_, lang_ ] := Enclose[
    Catch @ Module[ { parent, evalCell, newParent },
        parent = parentCell @ cell;

        (* The parent cell is the chat code block as expected, so attach there *)
        If[ chatCodeBlockQ @ parent, Throw @ AttachCodeButtons[ attached, parent, string, lang ] ];

        (* Otherwise, we have an EvaluationCell[] failure, so try to recover by retrying EvaluationCell[] *)
        evalCell = ConfirmMatch[ (FinishDynamic[ ]; EvaluationCell[ ]), _CellObject, "EvaluationCell" ];

        (* The chat code block should be the parent of the current evaluation cell *)
        newParent = If[ chatCodeBlockQ @ evalCell, evalCell, parentCell @ evalCell ];

        (* Finish attaching now that we have the correct cell *)
        If[ chatCodeBlockQ @ newParent,
            AttachCodeButtons[ attached, newParent, string, lang ]
        ]
    ],
    throwInternalFailure
];

AttachCodeButtons // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatCodeBlockQ*)
chatCodeBlockQ // beginDefinition;

(* Many operations that return cell objects can return $Failed, but error handling should be done elsewhere: *)
chatCodeBlockQ[ $Failed ] := False;

(* Cache the result, since we might be calling this multiple times on the same cell in AttachCodeButtons: *)
chatCodeBlockQ[ cell_CellObject ] := chatCodeBlockQ[ cell ] = chatCodeBlockQ[ cell, Developer`CellInformation @ cell ];

(* The expected style of a chat code block cell: *)
chatCodeBlockQ[ cell_, KeyValuePattern[ "Style" -> "ChatCodeBlock" ] ] := True;

(* Anything else means it's not a chat block: *)
chatCodeBlockQ[ cell_, _ ] := False;

chatCodeBlockQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ExclusionToggle*)
ExclusionToggle // beginDefinition;

ExclusionToggle[ _, { } ] := Null;

ExclusionToggle[ nbo_NotebookObject, cellObjects: { __CellObject } ] :=
    Enclose @ Module[ { cells, excluded, toggled },
        SelectionMove[ Confirm @ First[ cellObjects, $Failed ], Before, Cell, AutoScroll -> False ];
        cells    = ConfirmMatch[ NotebookRead @ cellObjects, { __Cell } ];
        excluded = MatchQ[ cells, { Cell[ __, "ChatExcluded", ___ ], ___ } ];
        toggled  = ConfirmMatch[ If[ excluded, includeChatCells @ cells, excludeChatCells @ cells ], { __Cell } ];
        setCurrentValue[ cellObjects, Deletable, True ];
        NotebookDelete @ cellObjects;
        NotebookWrite[ nbo, toggled, All ]
    ];

ExclusionToggle // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*includeChatCells*)
includeChatCells // beginDefinition;
includeChatCells[ cells_List ] := includeChatCells /@ cells;
includeChatCells[ cell_Cell ] := DeleteCases[ cell, "ChatExcluded" ];
includeChatCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*excludeChatCells*)
excludeChatCells // beginDefinition;
excludeChatCells[ cells_List ] := excludeChatCells /@ cells;
excludeChatCells[ cell: Cell[ __, "ChatExcluded", ___ ] ] := cell;
excludeChatCells[ Cell[ a_, b___String, c: OptionsPattern[ ] ] ] := Cell[ a, b, "ChatExcluded", c ];
excludeChatCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*WidgetSend*)
WidgetSend // beginDefinition;

WidgetSend[ cell_CellObject ] := withChatState @
    Block[ { $alwaysOpen = True, cellPrint = cellPrintAfter @ cell, $finalCell = cell, $AutomaticAssistance = True },
        SendChat @ cell
    ];

WidgetSend[ $Failed ] :=
    WidgetSend @ rootEvaluationCell[ ];

WidgetSend // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AskChat*)
AskChat // beginDefinition;

AskChat[ ] := AskChat[ InputNotebook[ ] ];

AskChat[ nbo_NotebookObject ] := AskChat[ nbo, SelectedCells @ nbo ];

AskChat[ nbo_NotebookObject, { selected_CellObject } ] := withChatState @
    Catch @ Module[ { selection, cell, obj },

        selection = Replace[
            NotebookRead @ nbo,
            "" | { } :> (
                SelectionMove[ selected, All, CellContents ];
                NotebookRead @ nbo
            )
        ];

        If[ MatchQ[ selection, "" | { } ], Throw @ Null ];

        cell = chatQueryCell @ selection;
        SelectionMove[ selected, After, Cell ];
        obj = cellPrint @ cell;
        SelectionMove[ obj, All, Cell ];
        selectionEvaluateCreateCell @ nbo
    ];

AskChat[ nbo_NotebookObject, { } ] := Null; (* No cells selected *)

AskChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatQueryCell*)
chatQueryCell // beginDefinition;
chatQueryCell[ s_String      ] := chatQueryCell0 @ StringTrim @ s;
chatQueryCell[ content_List  ] := chatQueryCell0 @ TextData @ content;
chatQueryCell[ text_TextData ] := chatQueryCell0 @ text;
chatQueryCell[ boxes_BoxData ] := chatQueryCell0 @ TextData @ Cell @ boxes;
chatQueryCell[ cell_Cell     ] := chatQueryCell0 @ TextData @ cell;
chatQueryCell[ boxes_        ] := chatQueryCell0 @ BoxData @ boxes;
chatQueryCell // endDefinition;

chatQueryCell0[ content_ ] := Cell[ content, "ChatQuery", GeneratedCell -> False, CellAutoOverwrite -> False ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*resolveAppContainer*)
resolveAppContainer // beginDefinition;

resolveAppContainer[ c_CellObject, nbo_NotebookObject ] := Enclose[
    Module[ { tags },
        Which[
            TrueQ @ $WorkspaceChat || MatchQ[ CurrentValue[ nbo, StyleDefinitions ], FrontEnd`FileName[ { "Wolfram" }, "WorkspaceChat.nb", ___ ] ],
                "Workspace",

            tags = Flatten @ List @ Replace[ AbsoluteCurrentValue[ c, CellTags ], Except[ _List | _String ] :> { } ]; (* Cloud may not get CellTags *)
            TrueQ @ $SidebarChat || AnyTrue[ tags, StringStartsQ[ "Sidebar" | "NotebookAssistantSidebar" ] ],
                ConfirmMatch[
                    Which[
                        MemberQ[ tags, Alternatives[ "NotebookAssistantSidebarCell" ] ],
                            c,
                        MemberQ[ tags, Alternatives[ "SidebarChatInputCell", "SidebarDockedCell", "SidebarSubDockedCell", "SidebarSourcesDockedCell", "SidebarChatTitleCell", "SidebarScrollingContentCell" ] ],
                            ParentCell @ c,
                        MemberQ[ tags, Alternatives[ "SidebarTopCell" ] ],
                            ParentCell @ ParentCell @ c,
                        (* new SidebarTopCell from sending a chat has uuid as a temporary cell tag, but asking for app container may occur before it gets a "real" cell tag *)
                        StringMatchQ[ First[ tags, "" ], RegularExpression["[A-Za-z0-9]{8}\\-[A-Za-z0-9]{4}\\-[A-Za-z0-9]{4}\\-[A-Za-z0-9]{4}\\-[A-Za-z0-9]{12}"] ],
                            ParentCell @ ParentCell @ c,
                        True,
                            None
                    ],
                    _CellObject,
                    "SidebarAppContainer"
                ],

            CurrentValue[ nbo, StyleDefinitions ] === "Chatbook.nb",
                "Chatbook",

            True,
                "Notebook"
        ]
    ],
    throwInternalFailure
];

resolveAppContainer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SendChat*)
SendChat // beginDefinition;

SendChat[ ] := SendChat @ rootEvaluationCell[ ];

SendChat[ evalCell_CellObject? chatExcludedQ, ___ ] := Null;

SendChat[ evalCell_CellObject ] := SendChat[ evalCell, parentNotebook @ evalCell ];

SendChat[ evalCell_CellObject, nbo_NotebookObject? queuedEvaluationsQ ] := Null;

SendChat[ evalCell_CellObject, nbo_NotebookObject ] :=
    withChatState @ SendChat[ evalCell, nbo, resolveAutoSettings @ currentChatSettings @ evalCell ];

SendChat[ evalCell_CellObject, nbo_NotebookObject, settings_Association? AssociationQ ] :=
    SendChat[ evalCell, nbo, settings, Lookup[ settings, "ShowMinimized", Automatic ] ];

SendChat[ evalCell_CellObject, nbo_NotebookObject, settings_, Automatic ] /; $cloudNotebooks :=
    SendChat[ evalCell, nbo, settings, False ];

SendChat[ evalCell_CellObject, nbo_NotebookObject, settings_, Automatic ] := withChatStateAndFEObjects[
    { evalCell, nbo },
    With[ { styles = cellStyles @ evalCell },
        Block[ { $autoOpen, $alwaysOpen = $alwaysOpen },
            $autoOpen = MemberQ[ styles, $$chatInputStyle ];
            $alwaysOpen = TrueQ[ $alwaysOpen || $autoOpen ];
            $enableLLMServices  = settings[ "EnableLLMServices" ];
            sendChat[ evalCell, nbo, resolveAppContainer[ evalCell, nbo ], addCellStyleSettings[ settings, styles ] ]
        ]
    ]
];

SendChat[ evalCell_CellObject, nbo_NotebookObject, settings_, minimized_ ] := withChatStateAndFEObjects[
    { evalCell, nbo },
    Block[ { $alwaysOpen = alwaysOpenQ[ settings, minimized ] },
        $enableLLMServices  = settings[ "EnableLLMServices" ];
        sendChat[ evalCell, nbo, resolveAppContainer[ evalCell, nbo ], addCellStyleSettings[ settings, evalCell ] ]
    ]
];

SendChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*addCellStyleSettings*)
addCellStyleSettings // beginDefinition;
addCellStyleSettings[ settings_, cell_CellObject ] := addCellStyleSettings[ settings, cellStyles @ cell ];
addCellStyleSettings[ settings_, $$excludeHistoryStyle ] := Association[ settings, "IncludeHistory" -> False ];
addCellStyleSettings[ settings_, _ ] := settings;
addCellStyleSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*queuedEvaluationsQ*)
queuedEvaluationsQ[ nbo_NotebookObject ] :=
    TrueQ[ Count[ Lookup[ Developer`CellInformation @ Cells @ nbo, "Evaluating" ], True ] > 1 ];

queuedEvaluationsQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*alwaysOpenQ*)
alwaysOpenQ // beginDefinition;
alwaysOpenQ[ _, _ ] /; $alwaysOpen := True;
alwaysOpenQ[ as_, True  ] := False;
alwaysOpenQ[ as_, False ] := True;
alwaysOpenQ[ as_, _     ] := StringQ @ as[ "BasePrompt" ] && StringFreeQ[ as[ "BasePrompt" ], $$severityTag ];
alwaysOpenQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*clearMinimizedChats*)
clearMinimizedChats // beginDefinition;

clearMinimizedChats[ nbo_NotebookObject ] := clearMinimizedChats[ nbo, Cells @ nbo ];

clearMinimizedChats[ nbo_, cells_ ] /; $cloudNotebooks := cells;

clearMinimizedChats[ nbo_NotebookObject, cells_List ] :=
    Module[ { outCells, closed, attached },
        outCells = Cells[ nbo, CellStyle -> $chatOutputStyles ];
        closed = Keys @ Select[ AssociationThread[ outCells -> CurrentValue[ outCells, CellOpen ] ], Not ];
        attached = Cells[ nbo, AttachedCell -> True, CellStyle -> "MinimizedChatIcon" ];
        removeTask /@ CurrentValue[ closed, { TaggingRules, "ChatNotebookSettings", "Task" } ];
        NotebookDelete @ Flatten @ { closed, attached };
        DeleteCases[ cells, Alternatives @@ closed ]
    ];

clearMinimizedChats // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toAPIKey*)
(* TODO: All this API key stuff can go away once LLMServices is available *)
toAPIKey[ key_String ] := key;

toAPIKey[ Automatic ] := toAPIKey[ Automatic, None ];

toAPIKey[ Automatic, id_ ] := checkAPIKey @ FirstCase[
    Unevaluated @ {
        systemCredential[ "OPENAI_API_KEY" ],
        Environment[ "OPENAI_API_KEY" ],
        apiKeyDialog[ ]
    },
    e_ :> With[ { key = e }, key /; MatchQ[ key, _? StringQ | Missing[ "DialogInputNotAllowed" ] ] ],
    throwFailure[ "NoAPIKey" ]
];

toAPIKey[ other___ ] := throwFailure[ "InvalidAPIKey", other ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*systemCredential*)
systemCredential // beginDefinition;
systemCredential[ name_String ] /; $CloudEvaluation := cloudSystemCredential @ name;
systemCredential[ name_String ] := SystemCredential @ name;
systemCredential // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cloudSystemCredential*)

(* FIXME: move all cloud workarounds to separate file and define global flag to turn off workarounds *)
cloudSystemCredential // beginDefinition;

(* Workaround for CLOUD-22865 *)
cloudSystemCredential[ name_String ] :=
    cloudSystemCredential[ name, PersistentSymbol[ "Chatbook/SystemCredential/" <> name ] ];

cloudSystemCredential[ name_, _Missing ] :=
    Missing[ "NotAvailable" ];

cloudSystemCredential[ name_, credential: HoldPattern[ _EncryptedObject ] ] :=
    cloudSystemCredential[ name, Decrypt[ $cloudEncryptHash, credential ] ];

cloudSystemCredential[ name_, credential_String ] :=
    credential;

cloudSystemCredential // endDefinition;


$cloudEncryptHash := Hash[ $CloudUserUUID, "SHA256", "HexString" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setSystemCredential*)
setSystemCredential // beginDefinition;
setSystemCredential[ name_, value_ ] /; $CloudEvaluation := setCloudSystemCredential[ name, value ];
setSystemCredential[ name_, value_ ] := (SystemCredential[ name ] = value);
setSystemCredential // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*setCloudSystemCredential*)
setCloudSystemCredential // beginDefinition;

setCloudSystemCredential[ name_, value_ ] := Enclose[
    Module[ { encrypted },
        encrypted = ConfirmMatch[ Encrypt[ $cloudEncryptHash, value ], _EncryptedObject, "Encrypt" ];
        PersistentSymbol[ "Chatbook/SystemCredential/" <> name ] = encrypted;
        ConfirmAssert[ cloudSystemCredential[ name ] === value, "CheckStoredCredential" ];
    ],
    throwInternalFailure[ setCloudSystemCredential[ name, value ], ## ] &
];

setCloudSystemCredential // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkAPIKey*)
checkAPIKey // beginDefinition;
checkAPIKey[ Missing[ "DialogInputNotAllowed" ] ] := Missing[ "DialogInputNotAllowed" ];
checkAPIKey[ key_String ] /; MatchQ[ getModelList @ key, { __String } ] := checkAPIKey[ key ] = key;
checkAPIKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*apiKeyDialog*)
apiKeyDialog // beginDefinition;

apiKeyDialog[ ] /; $dialogInputAllowed :=
    Enclose @ Module[ { result, key },
        result = ConfirmBy[ showAPIKeyDialog[ ], AssociationQ ];
        key    = ConfirmBy[ result[ "APIKey" ], StringQ ];

        If[ result[ "Save" ], setSystemCredential[ "OPENAI_API_KEY", key ] ];
        updateDynamics[ "Models" ];

        key
    ];

apiKeyDialog[ ] /; ! TrueQ @ $dialogInputAllowed :=
    Missing[ "DialogInputNotAllowed" ];

apiKeyDialog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*showAPIKeyDialog*)
showAPIKeyDialog // beginDefinition;

showAPIKeyDialog[ ] := AuthenticationDialog[
    FormObject[
        {
            "APIKey" -> <|
                "Masked"  -> True,
                "Label"   -> tr[ "ActionsAPIKeyDialogAPIKey" ],
                "Control" -> Function[
                    InputField[
                        ##,
                        FieldMasked           -> True,
                        FieldHint             -> "sk-...XXXX",
                        DefaultBaseStyle      -> "FormField",
                        DefaultFieldHintStyle -> "FormFieldHint",
                        ImageSize             -> { Scaled[ 1 ], Automatic }
                    ]
                ]
            |>,
            "Save" -> <| "Interpreter" -> "Boolean", "Label" -> tr[ "ActionsAPIKeyDialogSave" ] |>
        },
        AppearanceRules -> {
            "Title"       -> tr[ "ActionsAPIKeyDialogTitle" ],
            "Description" -> getAsset[ "APIKeyDialogDescription" ]
        }
    ],
    WindowSize     -> { 400, All },
    WindowElements -> { "StatusArea" }
];

showAPIKeyDialog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Paclet Assets*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getAsset*)
getAsset // beginDefinition;

getAsset[ name0_String? StringQ ] := Enclose[
    Module[ { name, dir, file, expr },
        name = StringDelete[ name0, ".wl"~~EndOfString ] <> ".wl";
        dir  = ConfirmBy[ $thisPaclet[ "AssetLocation", "AIAssistant" ], DirectoryQ, "Directory" ];
        file = ConfirmBy[ FileNameJoin @ { dir, name }, FileExistsQ, "File" ];
        expr = Confirm[ getAssetFile @ file, "Expression" ];
        getAsset[ name ] = expr
    ],
    throwInternalFailure
];

getAsset // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getAssetFile*)
getAssetFile // beginDefinition;

getAssetFile[ file_? FileExistsQ ] :=
    Block[
        {
            $Context     = "Wolfram`ChatNB`",
            $ContextPath = { "Wolfram`ChatNB`", "Wolfram`Chatbook`Common`", "System`" }
        },
        Get @ file
    ];

getAssetFile // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
