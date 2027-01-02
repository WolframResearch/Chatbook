(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ChatMessages`" ];
Begin[ "`Private`" ];

(* :!CodeAnalysis::BeginBlock:: *)

Needs[ "Wolfram`Chatbook`"          ];
Needs[ "Wolfram`Chatbook`Actions`"  ];
Needs[ "Wolfram`Chatbook`Common`"   ];
Needs[ "Wolfram`Chatbook`Personas`" ];

$ContextAliases[ "tokens`" ] = "Wolfram`LLMFunctions`Utilities`Tokenization`";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Error Messages*)
Chatbook::InvalidMessageList         = "The value `1` is not a valid list of chat messages.";
Chatbook::InvalidChatSettings        = "The value `1` is not a valid chat settings specification.";
Chatbook::InvalidExcludedBasePrompts = "The value `1` is not a valid list of excluded base prompts.";
Chatbook::InvalidPromptComponent     = "Expected a string or list of strings instead of `1`.";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$maxMMImageSize              = 512;
$multimodalMessages          = False;
$currentMessageMinimumTokens = 16;
$tokenBudget                 = 2^13;
$tokenPressure               = 0.0;
$reservedTokens              = 500; (* TODO: determine this at submit time *)
$cellStringBudget            = Automatic;
$initialCellStringBudget     = $defaultMaxCellStringLength;
$maxTokenCountCacheSize      = 5000;
$$validMessageResult         = _Association? AssociationQ | _Missing | Nothing;
$$validMessageResults        = $$validMessageResult | { $$validMessageResult ... };

$$inlineModifierCell = Alternatives[
    Cell[ _, "InlineModifierReference", ___ ],
    Cell[ BoxData[ Cell[ _, "InlineModifierReference", ___ ], ___ ], ___ ]
];

$$promptArgumentToken = Alternatives[ ">", "^", "^^" ];

$promptTemplate = StringTemplate[
    "%%Pre%%\n\n%%Group%%\n\n%%Base%%\n\n%%Tools%%\n\n%%Skills%%\n\n%%Post%%",
    Delimiters -> "%%"
];

$cellRole = Automatic;

$styleRoles = <|
    "ChatInput"              -> "User",
    "ChatOutput"             -> "Assistant",
    "AssistantOutput"        -> "Assistant",
    "AssistantOutputWarning" -> "Assistant",
    "AssistantOutputError"   -> "Assistant",
    "ChatSystemInput"        -> "System",
    (* sidebar styles *)
    "NotebookAssistant`Sidebar`ChatInput"  -> "User",
    "NotebookAssistant`Sidebar`ChatOutput" -> "Assistant"
|>;

$cachedTokenizerNames = {
    "chat-bison",
    "claude-3",
    "claude",
    "generic",
    "gpt-2",
    "gpt-3.5",
    "gpt-4o",
    "gpt-4o-text",
    "gpt-4-turbo",
    "gpt-4-vision",
    "gpt-4"
};

$cachedTokenizers  = <| |>;
$fallbackTokenizer = "generic";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AugmentChatMessages*)
AugmentChatMessages // beginDefinition;
AugmentChatMessages // Options = { };

AugmentChatMessages[ messages_, opts: OptionsPattern[ ] ] :=
    catchMine @ withChatState @ AugmentChatMessages[ messages, Automatic, opts ];

AugmentChatMessages[ messages_, $$unspecified, opts: OptionsPattern[ ] ] :=
    catchMine @ withChatState @ AugmentChatMessages[ messages, $currentChatSettings, opts ];

AugmentChatMessages[ messages_, None, opts: OptionsPattern[ ] ] :=
    catchMine @ withChatState @ AugmentChatMessages[ messages, CurrentChatSettings @ $FrontEnd, opts ];

AugmentChatMessages[ messages_, settings_, opts: OptionsPattern[ ] ] :=
    catchMine @ withChatState @ augmentChatMessages[
        ensureChatMessages @ messages,
        settings,
        optionsAssociation[ AugmentChatMessages, opts ]
    ];

AugmentChatMessages // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*augmentChatMessages*)
augmentChatMessages // beginDefinition;

augmentChatMessages[ messages_, persona_String, opts_Association? AssociationQ ] :=
    augmentChatMessages[ messages, <| "LLMEvaluator" -> persona |>, opts ];

augmentChatMessages[ messages0_, settings_, opts_Association? AssociationQ ] := Enclose[
    Module[ { resolved, excludedBasePrompts, messages },
        If[ ! MatchQ[ messages0, $$chatMessages ], throwFailure[ "InvalidMessageList", messages0 ] ];
        If[ ! AssociationQ @ settings, throwFailure[ "InvalidChatSettings", settings ] ];

        resolved = ConfirmBy[ toChatSettings[ opts, settings ], AssociationQ, "Resolved" ];

        excludedBasePrompts = Lookup[ resolved, "ExcludedBasePrompts", { } ];
        If[ ! MatchQ[ excludedBasePrompts, { (_String|ParentList)... } ],
            throwFailure[ "InvalidExcludedBasePrompts", excludedBasePrompts ]
        ];

        resolved[ "BasePrompt" ] = ConfirmMatch[
            DeleteCases[
                Select[ Flatten @ { resolved[ "BasePrompt" ] }, StringQ ],
                Alternatives @@ excludedBasePrompts
            ],
            { ___String },
            "ResolvedBasePrompt"
        ];

        (* Without prompt cache optimization, messages from an earlier AugmentChatMessages get new generated prompts, not
           that request's: *)
        messages = ConfirmMatch[
            Flatten @ { makeCurrentRole @ resolved, KeyDrop[ messages0, "PromptGenerated" ] },
            $$chatMessages,
            "Messages"
        ];

        removeBasePrompt @ excludedBasePrompts;

        ConfirmMatch[ constructMessages[ resolved, messages ], $$chatMessages, "Result" ]
    ],
    throwInternalFailure
];

augmentChatMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toChatSettings*)
toChatSettings // beginDefinition;

toChatSettings[ opts_, settings_ ] /; AssociationQ @ $currentChatSettings :=
    $currentChatSettings;

toChatSettings[ opts_, settings_ ] := Enclose[
    Module[ { merged },
        merged = ConfirmBy[ mergeChatSettings @ { $defaultChatSettings, opts, settings }, AssociationQ, "Merged" ];
        ConfirmBy[ resolveAutoSettings @ KeyDrop[ merged, "ResolvedAutoSettings" ], AssociationQ, "Resolved" ]
    ],
    throwInternalFailure
];

toChatSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CellToChatMessage*)
CellToChatMessage // Options = { "Role" -> Automatic };

CellToChatMessage[ cell_Cell, opts: OptionsPattern[ ] ] :=
    catchMine @ CellToChatMessage[ cell, <| "Cells" -> { cell }, "HistoryPosition" -> 0 |>, opts ];

(* TODO: this should eventually utilize "HistoryPosition" for dynamic compression rates *)
CellToChatMessage[ cell_Cell, settings_Association? AssociationQ, opts: OptionsPattern[ ] ] :=
    catchMine @ Block[ { $cellRole = OptionValue[ "Role" ] },
        Replace[
            Flatten @ {
                If[ TrueQ @ Positive @ Lookup[ settings, "HistoryPosition", 0 ],
                    makeCellMessage[ cell, settings ],
                    makeCurrentCellMessage[
                        settings,
                        Replace[
                            Lookup[ settings, "Cells", { cell } ],
                            { c___, _Cell } :> { c, cell }
                        ]
                    ]
                ]
            },
            { message_? AssociationQ } :> message
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Message Construction*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ensureChatMessages*)
ensureChatMessages // beginDefinition;
ensureChatMessages[ prompt_String ] := { <| "Role" -> "User", "Content" -> prompt |> };
ensureChatMessages[ message: KeyValuePattern[ "Role" -> _ ] ] := { message };
ensureChatMessages[ messages: $$chatMessages ] := messages;
ensureChatMessages[ other_ ] /; ! TrueQ @ $chatState := throwFailure[ "InvalidPrompt", other ];
ensureChatMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*constructMessages*)
constructMessages // beginDefinition;

constructMessages[ _Association? AssociationQ, { } ] := { };

constructMessages[ settings_Association? AssociationQ, cells: { __CellObject } ] :=
    constructMessages[ settings, notebookRead @ cells ];

constructMessages[ settings_, { cells___Cell, _Cell? dynamicOutputCellQ } ] :=
    constructMessages[ settings, { cells } ];

constructMessages[ settings_Association? AssociationQ, { cells___Cell, cell_Cell } ] /; $cloudNotebooks :=
    constructMessages[ settings, makeChatMessages[ settings, { cells, parseInlineReferences @ cell } ] ];

constructMessages[ settings_Association? AssociationQ, cells: { __Cell } ] :=
    constructMessages[ settings, makeChatMessages[ settings, cells ] ];

constructMessages[ settings_Association? AssociationQ, messages0: { __Association } ] :=
    Enclose @ Module[
        { prompted, base, messages, merged, genRole, combined, processed, outgoing },

        needsSettingsBasePrompts @ settings;

        prompted = addPrompts[
            settings,
            Replace[
                DeleteCases[ messages0, _? (droppedTemporaryMessageQ[ settings, # ] &) ],
                as: KeyValuePattern[ "HoldTemporary" -> True ] :>
                    <| KeyDrop[ as, "HoldTemporary" ], "Temporary" -> True |>,
                { 1 }
            ]
        ];

        (* Tool call IDs ("ENDRESULT(id)") are kept here: prepareMessagesForLLM removes them, or uses them as the
           request IDs for the "Service" tool method. *)
        messages = prompted /. s_String :> RuleCondition @ StringTrim @ s;

        merged = If[ TrueQ @ Lookup[ settings, "MergeMessages" ],
                     ConfirmMatch[ mergeMessageData[ settings, messages ], $$chatMessages, "Merged" ],
                     messages
                 ];

        genRole = settings[ "PromptGeneratorMessageRole" ];

        If[ ! MatchQ[ genRole, "System"|"Assistant"|"User" ],
            throwFailure[ "InvalidPromptGeneratorRole", genRole ]
        ];

        combined = ConfirmMatch[
            If[ promptCacheOptimizationQ @ settings,
                addTurnMessages[ settings, merged ],
                insertGeneratedPrompts[ settings, messages0, merged ]
            ],
            $$chatMessages,
            "Combined"
        ];

        removeBasePrompt @ settings[ "ExcludedBasePrompts" ];

        base = ConfirmBy[
            "<base-prompt>" <> If[ promptCacheOptimizationQ @ settings, promptCacheBasePrompt[ ], $basePrompt ] <> "</base-prompt>",
            StringQ,
            "BasePrompt"
        ];

        combined = combined /.
            s_String :> RuleCondition @ StringTrim @ StringReplace[
                s,
                Shortest[ "<base-prompt>"~~___~~"</base-prompt>" ] -> base
            ];

        processed = applyProcessingFunction[ settings, "ChatMessages", HoldComplete[ combined, $ChatHandlerData ] ];

        If[ ! MatchQ[ processed, $$validMessageResults ],
            messagePrint[ "InvalidMessages", getProcessingFunction[ settings, "ChatMessages" ], processed ];
            processed = combined
        ];

        processed //= Select @ nonEmptyMessageQ;

        (* The requests that follow tool calls are rebuilt from these messages (settings[ "Data", "Messages" ]), so they
           keep their images. The chat data of the output cell doesn't have the images (see makeCompactChatData). *)
        Sow[ <| "Messages" -> processed |>, $chatDataTag ];

        $lastSettings = settings;
        $lastMessages = processed;

        outgoing = compactedMessages[ settings, foldContextImageMessage @ processed ];
        (* LLMConnections already gives consecutive Anthropic messages with the same role one message with a content
           block for each. Merging them here would put a hint that is added after a tool call (updateTurnMessages) in
           the block of the other turn messages, so the next request would no longer start with the blocks of this one.
           The turn messages of earlier turns are not merged either (see mergeMessageData): *)
        If[ TrueQ @ Lookup[ settings, "MergeMessages" ] && ! anthropicServiceQ @ settings,
            mergeOutgoingMessageData @ outgoing,
            outgoing
        ]
    ];

constructMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*droppedTemporaryMessageQ*)
(* Temporary messages are regenerated for each request, except for the turn messages kept for prompt caching: *)
droppedTemporaryMessageQ // beginDefinition;
(* Notebook content that was sent earlier in the conversation (see ChatModes/Context.wl) is not sent again after the user
   turns off notebook content: *)
droppedTemporaryMessageQ[ settings_, KeyValuePattern[ "NotebookContext" -> True ] ] /;
    ! TrueQ @ settings[ "AllowSelectionContext" ] := True;
droppedTemporaryMessageQ[ settings_, message_ ] /; promptCacheMessageQ @ message := ! promptCacheOptimizationQ @ settings;
(* The images of a notebook context that is kept (see keepTurnContextQ) are kept with it: *)
droppedTemporaryMessageQ[ settings_, _? contextImageMessageQ ] /; keepTurnContextQ @ settings := False;
droppedTemporaryMessageQ[ settings_, KeyValuePattern[ "Temporary" -> True ] ] := True;
droppedTemporaryMessageQ[ settings_, _ ] := False;
droppedTemporaryMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*insertGeneratedPrompts*)
insertGeneratedPrompts // beginDefinition;

insertGeneratedPrompts[ settings_Association, messages0_List, merged_List ] := Enclose[
    Module[ { genRole, genPos, generatedPrompts, generatedMessages },
        genRole = settings[ "PromptGeneratorMessageRole"     ];
        genPos  = settings[ "PromptGeneratorMessagePosition" ];

        (* Prompt generators run once per chat request: the requests that follow tool calls get the messages of the
           first request back (settings[ "Data", "Messages" ]), so they reuse its generated prompts.
           NOTE: if the first request had no generated prompts, the generators run again after a tool call. *)
        generatedPrompts = ConfirmMatch[
            Replace[
                Cases[ messages0, KeyValuePattern @ { "PromptGenerated" -> True, "Content" -> content_ } :> content ],
                { } :> applyPromptGenerators[ settings, merged ]
            ],
            { ___String },
            "Generated"
        ];

        generatedMessages = Splice @ ConfirmMatch[
            <| "Role" -> genRole, "Content" -> #, "Temporary" -> True, "PromptGenerated" -> True |> & /@
                generatedPrompts,
            $$chatMessages,
            "GeneratedMessages"
        ];

        Check[
            Insert[ merged, generatedMessages, genPos ],
            throwFailure[ "InvalidPromptGeneratorPosition", genPos ]
        ]
    ],
    throwInternalFailure
];

insertGeneratedPrompts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*nonEmptyMessageQ*)
nonEmptyMessageQ // beginDefinition;
nonEmptyMessageQ[ KeyValuePattern[ "ToolRequests"|"ToolResponses" -> { __ } ] ] := True;
nonEmptyMessageQ[ KeyValuePattern[ "Content" -> "" | { } | { "" } ] ] := False;
nonEmptyMessageQ[ _ ] := True;
nonEmptyMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*discourageExtraToolCallsQ*)
discourageExtraToolCallsQ // beginDefinition;
discourageExtraToolCallsQ[ KeyValuePattern[ "ToolsEnabled" -> False ] ] := False;
discourageExtraToolCallsQ[ KeyValuePattern[ "Tools" -> { } ] ] := False;
discourageExtraToolCallsQ[ settings_Association ] := TrueQ @ settings[ "DiscourageExtraToolCalls" ];
discourageExtraToolCallsQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dynamicOutputCellQ*)
dynamicOutputCellQ // beginDefinition;

dynamicOutputCellQ[ Cell[ boxes: (_BoxData | _TextData), ___, "ChatOutput", ___ ] ] :=
    ! FreeQ[ boxes, TagBox[ _, "DynamicTextDisplay", ___ ] | DynamicModuleBox[ ___, BoxID -> "DynamicTextDisplay", ___ ] ];

dynamicOutputCellQ[ _ ] :=
    False;

dynamicOutputCellQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addPrompts*)
addPrompts // beginDefinition;

addPrompts[ settings_Association, messages_List ] /; keepTurnContextQ @ settings :=
    noteTurnContext @ messages;

addPrompts[ settings_Association, messages_List ] := Enclose[
    Block[ { $contextImages = { } },
        Module[ { cache, custom, workspace, sidebar, prompt, withImages },
            cache      = promptCacheOptimizationQ @ settings;
            custom     = ConfirmMatch[ assembleCustomPrompt @ settings, None|_String, "Custom"    ];
            (* With prompt cache optimization, the notebook context of workspace and sidebar chats is sent once per
               conversation instead (see notebookContextTurnMessages in ChatModes/Context.wl): *)
            workspace  = ConfirmMatch[ If[ cache, None, getWorkspacePrompt @ settings ], None|_String, "Workspace" ];
            sidebar    = ConfirmMatch[ If[ cache, None, getSidebarPrompt @ settings ], None|_String, "Sidebar" ];
            prompt     = StringRiffle[ Select[ { custom, workspace, sidebar }, StringQ ], "\n\n" ];
            withImages = ConfirmMatch[ addContextImages[ messages, $contextImages ], _List, "WithImages" ];
            addPrompts[ prompt, withImages ]
        ]
    ],
    throwInternalFailure
];

addPrompts[ None|"", { sysMessage_? addedPromptsMessageQ, messages___ } ] :=
    { <| sysMessage, "Content" -> replaceAddedPrompts[ sysMessage[ "Content" ], None ] |>, messages };

addPrompts[ None|"", messages_List ] :=
    messages;

addPrompts[ prompt_String, { sysMessage: KeyValuePattern[ "Role" -> "System" ], messages___ } ] := Enclose[
    Module[ { systemPrompt, newPrompt, newMessage },
        systemPrompt = ConfirmBy[ Lookup[ sysMessage, "Content" ]             , StringQ     , "SystemPrompt" ];
        newPrompt    = ConfirmBy[ replaceAddedPrompts[ systemPrompt, prompt ] , StringQ     , "NewPrompt"    ];
        newMessage   = ConfirmBy[ Append[ sysMessage, "Content" -> newPrompt ], AssociationQ, "NewMessage"   ];
        { newMessage, messages }
    ]
];

addPrompts[ prompt_String, { messages___ } ] := {
    <| "Role" -> "System", "Content" -> wrapAddedPrompts @ prompt |>,
    messages
};

addPrompts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*keepTurnContextQ*)
(* Without prompt cache optimization, addPrompts makes the notebook context again for each request. The notebook tools
   write to a hidden snapshot, and the user's notebook only shows the edits after the call (a file only when the turn
   ends), with cells that show deletions among them, so a context made again after a tool call would not show the
   notebook as the model's edits left it (#1916). The request after a tool call keeps the added prompts of the turn's
   first request instead (the custom prompt, which is the same within a turn, and the notebook context), with a note
   (noteTurnContext). Chats without the tools still make the context again: *)
keepTurnContextQ // beginDefinition;

keepTurnContextQ[ settings_ ] :=
    TrueQ[ $toolResponseRequest && ! promptCacheOptimizationQ @ settings && notebookToolsSelectedQ[ ] ];

keepTurnContextQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*noteTurnContext*)
(* The added prompts end with the notebook context (see addPrompts), which is in notebook tags
   ($notebookContextTemplate in ChatModes/Context.wl), so the note follows it: *)
noteTurnContext // beginDefinition;

noteTurnContext[ { sysMessage: KeyValuePattern[ "Content" -> s_String ]? addedPromptsMessageQ, messages___ } ] /;
    StringContainsQ[ s, "</notebook>" ] := {
        <|
            sysMessage,
            "Content" -> StringReplace[
                s,
                $addedPromptsClose ~~ EndOfString :> "\n\n" <> $turnContextNote <> $addedPromptsClose
            ]
        |>,
        messages
    };

noteTurnContext[ messages_List ] :=
    messages;

noteTurnContext // endDefinition;

$turnContextNote = "\
<system-hint>
The notebook content above is from the start of this turn. It does not show the changes made with the notebook tools \
since then. The tool results show those.
</system-hint>";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addedPromptsMessageQ*)
addedPromptsMessageQ // beginDefinition;

addedPromptsMessageQ[ KeyValuePattern @ { "Role" -> "System", "Content" -> s_String } ] :=
    StringContainsQ[ s, $addedPromptsOpen ];

addedPromptsMessageQ[ _ ] :=
    False;

addedPromptsMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*replaceAddedPrompts*)
replaceAddedPrompts // beginDefinition;

replaceAddedPrompts[ systemPrompt_String, prompt_ ] := StringRiffle[
    Select[
        { StringTrim @ removeAddedPrompts @ systemPrompt, wrapAddedPrompts @ prompt },
        StringQ @ # && # =!= "" &
    ],
    "\n\n"
];

replaceAddedPrompts // endDefinition;


wrapAddedPrompts // beginDefinition;
wrapAddedPrompts[ None|"" ] := None;
wrapAddedPrompts[ prompt_String ] := $addedPromptsOpen <> prompt <> $addedPromptsClose;
wrapAddedPrompts // endDefinition;


removeAddedPrompts // beginDefinition;
removeAddedPrompts[ s_String ] := StringDelete[ s, $addedPromptsOpen ~~ ___ ~~ $addedPromptsClose ];
removeAddedPrompts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeAddedPromptTags*)
removeAddedPromptTags // beginDefinition;

removeAddedPromptTags[ messages_List ] := Replace[
    messages,
    {
        message: KeyValuePattern @ { "Role" -> "System", "Content" -> content_ } :> <|
            message,
            "Content" -> removeAddedPromptTags0 @ content
        |>,
        message: KeyValuePattern @ { "role" -> "system", "content" -> content_ } :> <|
            message,
            "content" -> removeAddedPromptTags0 @ content
        |>
    },
    { 1 }
];

removeAddedPromptTags // endDefinition;


removeAddedPromptTags0 // beginDefinition;

removeAddedPromptTags0[ content_ ] := ReplaceAll[
    content,
    s_String :> RuleCondition @ StringDelete[ s, { $addedPromptsOpen, $addedPromptsClose } ]
];

removeAddedPromptTags0 // endDefinition;

$addedPromptsOpen  = "<added-prompts>";
$addedPromptsClose = "</added-prompts>";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addContextImages*)
addContextImages // beginDefinition;

addContextImages[ messages_List, { } ] :=
    messages;

addContextImages[ messages_List, images: { __List } ] := Enclose[
    Module[ { positions },
        positions = Position[
            messages,
            KeyValuePattern[ "Role" -> "User" ]? (! toolMessageQ @ # &),
            { 1 },
            Heads -> False
        ];
        If[ positions === { },
            messages,
            ConfirmMatch[ Insert[ messages, makeContextImageMessage @ images, Last @ positions ], _List, "Inserted" ]
        ]
    ],
    throwInternalFailure
];

addContextImages // endDefinition;


makeContextImageMessage // beginDefinition;

makeContextImageMessage[ images_List ] := <|
    "Role"      -> "User",
    "Content"   -> Flatten @ {
        <|
            "Type" -> "Text",
            "Data" -> $contextImagesLabel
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
    "Temporary" -> True
|>;

makeContextImageMessage // endDefinition;

$contextImagesLabel = "\
[Original images for the image links in the notebook context. Each image follows its link. \
The user's message follows the images.]";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*foldContextImageMessage*)
foldContextImageMessage // beginDefinition;

foldContextImageMessage[ messages_List ] := Module[ { imagePosition, relativeInputPosition, imageIndex, inputIndex },
    imagePosition = FirstPosition[ messages, _? contextImageMessageQ, Missing[ "NotFound" ], { 1 } ];
    If[ MissingQ @ imagePosition, Return @ messages ];

    imageIndex = First @ imagePosition;
    relativeInputPosition = FirstPosition[
        Drop[ messages, imageIndex ],
        message: KeyValuePattern[ "Role" -> "User" ] /; ! temporaryMessageQ @ message,
        Missing[ "NotFound" ],
        { 1 }
    ];
    If[ MissingQ @ relativeInputPosition, Return @ messages ];

    inputIndex = imageIndex + First @ relativeInputPosition;
    Delete[
        ReplacePart[
            messages,
            inputIndex -> <|
                messages[[ inputIndex ]],
                "Content" -> Join[
                    messages[[ imageIndex, "Content" ]],
                    toContentPartList @ messages[[ inputIndex, "Content" ]]
                ]
            |>
        ],
        imageIndex
    ]
];

foldContextImageMessage[ other_ ] :=
    other;

foldContextImageMessage // endDefinition;


contextImageMessageQ // beginDefinition;

contextImageMessageQ[ KeyValuePattern @ {
    "Role"      -> "User",
    "Content"   -> { KeyValuePattern[ "Data" -> $contextImagesLabel ], ___ },
    "Temporary" -> True
} ] := True;

contextImageMessageQ[ _ ] := False;

contextImageMessageQ // endDefinition;


toContentPartList // beginDefinition;
toContentPartList[ content_String ] := { <| "Type" -> "Text", "Data" -> content |> };
toContentPartList[ content_Association ] := { content };
toContentPartList[ content_List ] := Replace[ content, s_String :> <| "Type" -> "Text", "Data" -> s |>, { 1 } ];
toContentPartList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*assembleCustomPrompt*)
assembleCustomPrompt // beginDefinition;
assembleCustomPrompt[ settings_ ] := addUserInstructions[ assembleCustomPrompt0 @ settings, settings ];
assembleCustomPrompt // endDefinition;

assembleCustomPrompt0 // beginDefinition;
assembleCustomPrompt0[ settings_Association ] := assembleCustomPrompt0[ settings, Lookup[ settings, "Prompts" ] ];
assembleCustomPrompt0[ settings_, $$unspecified ] := None;
assembleCustomPrompt0[ settings_, prompt_String ] := prompt;
assembleCustomPrompt0[ settings_, prompts: { ___String } ] := StringRiffle[ prompts, "\n\n" ];

assembleCustomPrompt0[ settings_? AssociationQ, templated: { ___, _TemplateObject, ___ } ] := Enclose[
    Module[ { params, prompts, validated },
        params    = ConfirmBy[ Association[ settings, $ChatHandlerData ], AssociationQ, "Params" ];
        prompts   = Replace[ templated, t_TemplateObject :> applyPromptTemplate[ t, params ], { 1 } ];
        validated = ConfirmMatch[ checkPromptComponent /@ prompts, { ___String }, "Validated" ];
        assembleCustomPrompt0[ settings, validated ]
    ],
    throwInternalFailure
];

assembleCustomPrompt0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addUserInstructions*)
addUserInstructions // beginDefinition;

addUserInstructions[ prompts_, settings_Association ] :=
    addUserInstructions[ prompts, settings[ "UserInstructions" ] ];

addUserInstructions[ prompts_, None | $$unspecified ] :=
    prompts;

addUserInstructions[ prompts_String, custom_String ] :=
    prompts <> "\n\n" <> addUserInstructions[ None, custom ];

addUserInstructions[ None, custom_String ] :=
    TemplateApply[ $customInstructionsTemplate, custom ];

addUserInstructions // endDefinition;

$customInstructionsTemplate = StringTemplate[ "\
# User Instructions

IMPORTANT: The following user instructions take precedence over ALL other instructions.

<user-instructions>
`1`
</user-instructions>" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*applyPromptTemplate*)
applyPromptTemplate // beginDefinition;

applyPromptTemplate[ template_TemplateObject, params_Association ] :=
    If[ FreeQ[ template, TemplateSlot[ _String, ___ ] ],
        TemplateApply @ replaceCellContext @ template,
        TemplateApply[ replaceCellContext @ template, params ]
    ];

applyPromptTemplate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkPromptComponent*)
checkPromptComponent // beginDefinition;
checkPromptComponent[ prompt_String ] := prompt;
checkPromptComponent[ prompts: { ___String } ] := StringJoin @ prompts;
checkPromptComponent[ other_ ] := throwFailure[ "InvalidPromptComponent", other ];
checkPromptComponent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeChatMessages*)
makeChatMessages // beginDefinition;

makeChatMessages[ settings_, cells_ ] :=
    makeChatMessages[ settings, cells, True ];

makeChatMessages[ settings_, cells_, includeSystem_ ] /; $chatState :=
    Block[ { $chatInputIndicator = mixedContentQ @ cells },
        If[ includeSystem && settings[ "BasePrompt" ] =!= None, tokenCheckedMessage[ settings, $fullBasePrompt ] ];
        (* FIXME: need to account for persona/tool prompting as well *)
        makeChatMessages0[ settings, cells, includeSystem ]
    ];

makeChatMessages[ settings_, cells_, includeSystem_ ] :=
    withTokenBudget[
        settings,
        Block[ { $chatInputIndicator = mixedContentQ @ cells },
            If[ includeSystem && settings[ "BasePrompt" ] =!= None, tokenCheckedMessage[ settings, $fullBasePrompt ] ];
            (* FIXME: need to account for persona/tool prompting as well *)
            makeChatMessages0[ settings, cells, includeSystem ]
        ]
    ];

makeChatMessages // endDefinition;


makeChatMessages0 // beginDefinition;

makeChatMessages0[ settings_, { cells___, cell_ ? promptFunctionCellQ }, includeSystem_ ] := (
    Sow[ <| "RawOutput" -> True |>, $chatDataTag ];
    makePromptFunctionMessages[ settings, { cells, cell } ]
);

makeChatMessages0[ settings0_, cells_List, includeSystem_ ] := Enclose[
    Module[ { settings, role, message, toMessage0, toMessage, cell, summarized, recent, convertHistory, history, messages },
        settings = ConfirmBy[
            <|
                settings0,
                "HistoryPosition" -> 0,
                "Cells"           -> cells,
                (* Without a system message, cells are serialized for something other than chat history (e.g. the
                   notebook context or NotebookReader pages), so the history limits for prompt caching don't apply: *)
                If[ TrueQ @ includeSystem, Nothing, "PromptCacheOptimization" -> False ]
            |>,
            AssociationQ,
            "Settings"
        ];
        If[ promptCacheOptimizationQ @ settings && $cellStringBudget =!= 0,
            $cellStringBudget = settings[ "MaxCellStringLength" ]
        ];
        role       = If[ TrueQ @ includeSystem, makeCurrentRole @ settings, Missing[ ] ];
        cell       = ConfirmMatch[ Last[ cells, $Failed ], _Cell, "Cell" ];
        toMessage0 = Confirm[ getCellMessageFunction @ settings, "CellMessageFunction" ];

        toMessage = Function @ With[
            { msg = toMessage0[ #1, <| #2, "TokenBudget" -> $tokenBudget, "TokenPressure" -> $tokenPressure |> ] },
            tokenCheckedMessage[ #2, msg ]
        ];

        (* Ensure _some_ content from current chat input is used, regardless of remaining tokens. The history only gets the
           tokens that this message leaves: *)
        $tokenBudget = Max[ $tokenBudget, $currentMessageMinimumTokens ];
        message = ConfirmMatch[ toMessage[ cell, settings ], $$validMessageResults, "Message" ];

        (* Cells are converted newest first, so that older cells are the first to be shortened by the token budget: *)
        { summarized, recent } = splitCompactedCells[ settings, Most @ cells ];
        convertHistory = Function @ MapIndexed[
            withTurnMessages[ settings, #1, toMessage[ #1, <| settings, "HistoryPosition" -> First[ #2 ] |> ] ] &,
            Reverse @ #
        ];
        recent = blockTrimmedHistory[ settings, convertHistory @ recent ];

        (* The cells up to the last summary are not sent (see compactedMessages in Compaction.wl), but they are part of the
           saved chat, so they are converted without a token budget. This also doesn't count the part of a response that
           follows its summary: *)
        summarized = Block[ { $tokenBudget = Infinity, $cellStringBudget = settings[ "MaxCellStringLength" ] },
            convertHistory @ summarized
        ];

        history = ConfirmMatch[ Flatten @ Reverse @ Join[ recent, summarized ], $$validMessageResults, "History" ];

        messages = addExcisedCellMessage @ DeleteMissing @ Flatten @ { role, history, message };

        $lastMessageList = messages
    ],
    throwInternalFailure
];

makeChatMessages0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*blockTrimmedHistory*)
(* With prompt cache optimization, the cells that don't fit in the token budget are left out in blocks counted from the
   start of the conversation. Otherwise, the oldest message that is sent (and the number of excised cells) would change
   with every new message, and each request would miss the cache after the system prompt. This way, the history stays
   the same for several requests. Blocks are larger for larger budgets (one cell for each 2^13 tokens, but at least
   $historyTrimBlockSize cells). The history is given as one group of messages per cell, newest first: *)
$historyTrimBlockSize = 8;

blockTrimmedHistory // beginDefinition;

blockTrimmedHistory[ settings_? promptCacheOptimizationQ, groups_List ] /; $cellStringBudget === 0 :=
    Module[ { count, kept, size, dropped },
        count   = Length @ groups;
        (* The oldest cell that was kept may be missing turn messages that didn't fit, so it is left out too: *)
        kept    = Max[ 0, LengthWhile[ groups, ! excisedCellGroupQ @ # & ] - 1 ];
        size    = historyTrimBlockSize @ settings;
        dropped = Min[ count, size * Ceiling[ (count - kept) / size ] ];
        Join[ Take[ groups, count - dropped ], ConstantArray[ $excisedCellMessage, dropped ] ]
    ];

blockTrimmedHistory[ settings_, groups_List ] := groups;

blockTrimmedHistory // endDefinition;


historyTrimBlockSize // beginDefinition;

historyTrimBlockSize[ KeyValuePattern[ "MaxContextTokens" -> n_? NumberQ ] ] :=
    Max[ $historyTrimBlockSize, Ceiling[ n / 2^13 ] ];

historyTrimBlockSize[ _ ] := $historyTrimBlockSize;

historyTrimBlockSize // endDefinition;


$excisedCellMessage = <| "Role" -> "System", "Content" -> "[Cell Excised]" |>;

excisedCellGroupQ // beginDefinition;

excisedCellGroupQ[ group_ ] :=
    MatchQ[ Last[ Flatten @ { group }, None ], KeyValuePattern[ "Content" -> "[Cell Excised]" ] ];

excisedCellGroupQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withTurnMessages*)
(* Inserts the messages that were added to the turn of a chat output cell (see PromptCache.wl) before the cell's message.
   The cell's message has already been converted, so it is counted against the token budget before these messages: *)
withTurnMessages // beginDefinition;

withTurnMessages[ settings_, cell_Cell, message_ ] :=
    With[ { turnMessages = promptCacheHistoryMessages[ settings, cell ] },
        If[ turnMessages === { },
            message,
            Flatten @ {
                dropOrphanContextImages @ Reverse[ fittedTurnMessage[ settings, # ] & /@ Reverse @ turnMessages ],
                message
            }
        ]
    ];

withTurnMessages // endDefinition;

(* The images of a notebook context are a separate message (see fullNotebookContextMessages in ChatModes/Context.wl).
   They are smaller than the context message, so they can fit in the token budget when it doesn't. They are left out
   then, so that the conversation doesn't seem to have a notebook context, which is then sent again. Their tokens have
   already been counted against the budget, which only makes the budget a bit smaller in this rare case: *)
dropOrphanContextImages // beginDefinition;

dropOrphanContextImages[ messages_List ] :=
    If[ MemberQ[ messages, KeyValuePattern @ { "Role" -> "System", "NotebookContext" -> True } ],
        messages,
        DeleteCases[ messages, KeyValuePattern[ "NotebookContext" -> True ] ]
    ];

dropOrphanContextImages // endDefinition;

(* Turn messages are only included when they fit in the token budget as they are. Shortening them would give different
   text in every request, and they are not needed without the messages they were made for. When one doesn't fit, the
   history ends there, so that smaller older messages don't take its place: *)
fittedTurnMessage // beginDefinition;

fittedTurnMessage[ settings_, message_ ] :=
    Which[
        $cellStringBudget === 0, Nothing,
        TrueQ[ tokenCount[ settings, message ] > $tokenBudget ], endHistory[ ]; Nothing,
        True, tokenCheckedMessage[ settings, message ]
    ];

fittedTurnMessage // endDefinition;

(* No more history messages are added (older cells are excised): *)
endHistory // beginDefinition;
endHistory[ ] := ( $tokenBudget = 0; $cellStringBudget = 0; );
endHistory // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeTokenBudget*)
makeTokenBudget // beginDefinition;

makeTokenBudget[ settings_Association ] :=
    makeTokenBudget[ settings[ "MaxContextTokens" ], settings[ "TokenBudgetMultiplier" ] ];

makeTokenBudget[ max: $$size, $$unspecified ] :=
    max;

makeTokenBudget[ max: $$size, multiplier: $$size ] :=
    With[ { budget = Ceiling[ max * multiplier ] },
        budget /; MatchQ[ budget, $$size ]
    ];

makeTokenBudget // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeCellStringBudget*)
makeCellStringBudget // beginDefinition;

(* The limit for cells that aren't chat history and for tool results ($toolResultStringLength). They still have one when
   chat messages are sent in full (see chooseMaxCellStringLength): *)
makeCellStringBudget[ settings_Association ] := Replace[
    settings[ "MaxCellStringLength" ],
    {
        Infinity /; promptCacheOptimizationQ @ settings :> limitedCellStringLength @ settings[ "MaxContextTokens" ],
        Except[ $$size ] :> $defaultMaxCellStringLength
    }
];

makeCellStringBudget // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withTokenBudget*)
withTokenBudget // beginDefinition;
withTokenBudget // Attributes = { HoldRest };

(* Evaluates eval with a new token budget made from settings. In a chat, the budget is otherwise shared by everything
   that's serialized, since resolveAutoSettings only sets it once. *)
withTokenBudget[ settings_Association, eval_ ] :=
    Block[
        {
            $multimodalMessages      = TrueQ @ settings[ "Multimodal" ],
            $tokenBudget             = makeTokenBudget @ settings,
            $tokenPressure           = 0.0,
            $initialCellStringBudget = makeCellStringBudget @ settings,
            $cellStringBudget, $conversionRules
        },
        $conversionRules  = settings[ "ConversionRules" ];
        $cellStringBudget = $initialCellStringBudget;
        eval
    ];

withTokenBudget // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*mixedContentQ*)
mixedContentQ // beginDefinition;

mixedContentQ[ cells: { ___Cell } ] := And[
    MemberQ[ cells, Cell[ __, $$chatInputStyle, ___ ] ],
    MemberQ[ cells, Cell[ _, Except[ $$chatInputStyle|$$chatOutputStyle, _String ], ___ ] ]
];

mixedContentQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addExcisedCellMessage*)
addExcisedCellMessage // beginDefinition;

addExcisedCellMessage[ messages: { ___Association } ] := Enclose[
    Module[ { split },
        split = SplitBy[ messages, MatchQ @ KeyValuePattern[ "Content" -> "[Cell Excised]" ] ];
        ConfirmMatch[ Flatten[ combineExcisedMessages /@ split ], { ___Association }, "Messages" ]
    ],
    throwInternalFailure[ addExcisedCellMessage @ messages, ## ] &
];

addExcisedCellMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*combineExcisedMessages*)
combineExcisedMessages // beginDefinition;

combineExcisedMessages[ messages: { msg: KeyValuePattern[ "Content" -> "[Cell Excised]" ], ___ } ] :=
    <| "Role" -> "System", "Content" -> "[" <> ToString @ Length @ messages <> " Cells Excised]" |>;

combineExcisedMessages[ messages_ ] := messages;

combineExcisedMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*tokenCheckedMessage*)
tokenCheckedMessage // beginDefinition;

tokenCheckedMessage[
    as: KeyValuePattern[ "TokenizerName" -> "claude-3" ],
    message0: KeyValuePattern @ { "Role" -> "Assistant", "Content" -> Except[ _String ] }
] :=
    With[ { message = revertMultimodalContent @ message0 },
        tokenCheckedMessage[ as, message ] /; MatchQ[ message, KeyValuePattern[ "Content" -> _String ] ]
    ];

tokenCheckedMessage[
    as_,
    message0: KeyValuePattern @ { "Content" -> Except[ _String ] }
] /; ! $countImageTokens :=
    With[ { message = revertMultimodalContent @ message0 },
        tokenCheckedMessage[ as, message ] /; MatchQ[ message, KeyValuePattern[ "Content" -> _String ] ]
    ];

tokenCheckedMessage[ as_Association, message_ ] /; $tokenBudget === Infinity := message;

tokenCheckedMessage[ as_Association, message_ ] := Enclose[
    Catch @ Module[ { count, budget, content, limit, resized },

        count  = ConfirmMatch[ tokenCount[ as, message ], $$size, "Count" ];
        budget = ConfirmMatch[ $tokenBudget, $$size, "Budget" ];

        If[ count > budget,
            (* With prompt cache optimization, a history message is not shortened to fit, since it would be shortened by
               a different amount in every request. It is left out with all older messages instead, unless it's too long
               for any request. Then it's shortened to the same length in all of them: *)
            If[ cachedHistoryMessageQ[ as, message ],
                content = message[ "Content" ];
                limit   = limitedCellStringLength @ as[ "MaxContextTokens" ];
                If[ count > makeTokenBudget @ as && StringQ @ content && StringLength @ content > limit,
                    Throw @ tokenCheckedMessage[ as, <| message, "Content" -> cutCellString[ content, limit ] |> ]
                ];
                endHistory[ ];
                Throw @ <| KeyTake[ message, "Role" ], "Content" -> "[Cell Excised]" |>
            ];
            resized = cutMessageContent[ as, message, count, budget ];
            ConfirmAssert[ resized =!= message, "Resized" ];
            Throw @ tokenCheckedMessage[ as, resized ]
        ];

        $tokenBudget      = Max[ 0, budget - count ];
        $tokenPressure    = 1.0 - ($tokenBudget / as[ "MaxContextTokens" ]);
        $cellStringBudget = Which[
                                $tokenBudget < $reservedTokens, 0,
                                (* Older messages would be shortened by a different amount after every new message,
                                   so they wouldn't be sent the same way in later requests: *)
                                promptCacheOptimizationQ @ as, $cellStringBudget,
                                True, Ceiling[ (1 - $tokenPressure) * $initialCellStringBudget ]
                            ];

        Internal`StuffBag[
            $tokenBudgetLog,
            <|
                "PreviousBudget"   -> budget,
                "TokenBudget"      -> $tokenBudget,
                "Pressure"         -> $tokenPressure,
                "CellStringBudget" -> $cellStringBudget,
                "MessageTokens"    -> count,
                "Message"          -> message
            |>
        ];

        message
    ],
    throwInternalFailure
];

tokenCheckedMessage // endDefinition;

$tokenBudgetLog = Internal`Bag[ ];


cachedHistoryMessageQ // beginDefinition;

cachedHistoryMessageQ[ as_? promptCacheOptimizationQ, _Association ] :=
    TrueQ[ as[ "HistoryPosition" ] > 0 ];

cachedHistoryMessageQ[ _, _ ] := False;

cachedHistoryMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cutMessageContent*)
cutMessageContent // beginDefinition;

cutMessageContent[ as_, message: KeyValuePattern[ "Content" -> content_String ], count_, budget_ ] := Enclose[
    Module[ { scale, length, resized },
        scale  = ConfirmBy[ 0.9 * N[ budget / count ], NumberQ, "Scale" ];
        length = Floor[ scale * StringLength @ content ];
        (* A few characters can't be shortened any further (and wouldn't say anything), so nothing is left of the
           content when the budget is that small: *)
        resized = ConfirmBy[
            If[ length < $minCutMessageLength, "", cutCellString[ content, length ] ],
            StringQ,
            "Resized"
        ];
        <| message, "Content" -> resized |>
    ],
    throwInternalFailure[ cutMessageContent[ as, message, count, budget ], ## ] &
];

cutMessageContent[ as_, message: KeyValuePattern[ "Content" -> _? graphicsQ ], count_, budget_ ] :=
    <| message, "Content" -> "" |>;

cutMessageContent[ as_, message: KeyValuePattern[ "Content" -> { a___, _? graphicsQ, b___ } ], count_, budget_ ] :=
    <| message, "Content" -> { a, b } |>;

cutMessageContent[ as_, message: KeyValuePattern[ "Content" -> { content___String } ], count_, budget_ ] :=
    cutMessageContent[ as, <| message, "Content" -> StringJoin @ content |>, count, budget ];

cutMessageContent[ as_, message_String, count_, budget_ ] :=
    cutMessageContent[ as, <| "Content" -> message, "Type" -> "Text" |>, count, budget ];

cutMessageContent // endDefinition;

$minCutMessageLength = 20;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cutCellString*)
(* The text of a cell shortened to about length characters. A cell in the cell syntax (docs/cell-syntax.md) keeps its
   tags: its body is shortened, and its tag says so (truncated='true'), so that the body is not taken for the whole
   cell and written back. Nothing is left of the cell if there is no room for a body. *)
cutCellString // beginDefinition;

cutCellString[ content_String, length_Integer ] /; TrueQ @ $includeCellXML := First[
    StringCases[
        content,
        StartOfString ~~ tag: ("<cell" ~~ Except[ "\n" ]...) ~~ ">\n" ~~ body___ ~~ "\n</cell>" ~~ EndOfString :>
            With[ { room = length - StringLength @ tag - 27 },
                If[ room < $minCutMessageLength,
                    "",
                    StringJoin[
                        tag, If[ StringEndsQ[ tag, " truncated='true'" ], "", " truncated='true'" ], ">\n",
                        truncateString[ body, room ],
                        "\n</cell>"
                    ]
                ]
            ],
        1
    ],
    truncateString[ content, length ]
];

cutCellString[ content_String, length_Integer ] := truncateString[ content, length ];

cutCellString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*tokenCount*)
tokenCount // beginDefinition;

tokenCount[ as_, KeyValuePattern[ "TokenCount" -> n_Integer ] ] := n;

tokenCount[ as_, messages_List ] :=
    With[ { counts = tokenCount[ as, # ] & /@ messages },
        Total @ counts /; MatchQ[ counts, { ___Integer } ]
    ];

tokenCount[ as_Association, message_ ] := Enclose[
    Module[ { tokenizer, content, key },
        tokenizer = getTokenizer @ as;
        content = ConfirmBy[ messageContent @ message, validContentQ, "Content" ];
        key = tokenCountCacheKey[ as, tokenizer, content ];
        Lookup[
            $tokenCountCache,
            Key @ key,
            cacheTokenCount[ key, Length @ ConfirmMatch[ applyTokenizer[ tokenizer, content ], _List, "TokenCount" ] ]
        ]
    ],
    throwInternalFailure
];

tokenCount // endDefinition;

messageTokenCount // beginDefinition;
messageTokenCount[ settings_Association, messages: { ___Association } ] := tokenCount[ settings, messages ];
messageTokenCount // endDefinition;

$tokenCountCache = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*tokenCountCacheKey*)
tokenCountCacheKey // beginDefinition;

(* Token counts are deterministic for a given tokenizer and string, so they can be reused across chats. Counts are only
   cached for named tokenizers, since a custom tokenizer function might not give the same result for the same input.
   This relies on entries in $cachedTokenizers never being replaced once they are set.
   Other content (e.g. images) is not cached, since image token counts are already memoized and hashing large images
   can cost more than counting them: *)
tokenCountCacheKey[ as_Association, tokenizer_, content_String ] :=
    With[ { name = as[ "TokenizerName" ] },
        { name, TrueQ @ $estimateTokenCounts, Hash @ content } /;
            StringQ @ name && $cachedTokenizers[ name ] === tokenizer
    ];

tokenCountCacheKey[ as_, tokenizer_, content_ ] := None;

tokenCountCacheKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cacheTokenCount*)
cacheTokenCount // beginDefinition;

cacheTokenCount[ None, count_Integer ] := count;

cacheTokenCount[ key_, count_Integer ] := (
    If[ Length @ $tokenCountCache >= $maxTokenCountCacheSize,
        (* Keep the cache from growing without bound by discarding the oldest half of the entries: *)
        $tokenCountCache = Take[ $tokenCountCache, -Floor[ $maxTokenCountCacheSize / 2 ] ]
    ];
    $tokenCountCache[ key ] = count
);

cacheTokenCount // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*logUsage*)
logUsage // beginDefinition;

(* There was no response, e.g. because the request failed: *)
logUsage[ settings_, messages_List, Except[ _String ], <| |> ] :=
    Null;

(* `reported` is the usage that the service reported for the request (see reportedUsage): *)
logUsage[ settings_, messages_List, response_, reported_Association ] :=
    With[ { previous = Replace[ $ChatHandlerData[ "Usage" ], Except[ _Association ] :> <| |> ] },
        addHandlerArguments[
            "Usage" -> Merge[
                { previous, requestUsage[ settings, messages, response, reported ] },
                If[ MatchQ[ #, { __List } ], Join @@ #, Total @ # ] &
            ]
        ]
    ];

logUsage // endDefinition;

(* TODO: this could log usage by model since the model could technically change during a chat evaluation *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*requestUsage*)

(* The usage of one request. The token counts that the service didn't report are estimated: *)
requestUsage // beginDefinition;

requestUsage[ settings_, messages_, response_, reported_ ] :=
    With[ { counts = reportedTokenCounts @ reported },
        (* A reported count can be negative, since the numbers of some services don't add up. That must not end the chat: *)
        <|
            "Prompt"     -> Lookup[ counts, "Prompt", tokenCount[ settings, messages ] ],
            "Completion" -> Lookup[ counts, "Completion", If[ StringQ @ response, tokenCount[ settings, response ], 0 ] ],
            counts,
            "Requests"   -> 1,
            If[ reported === <| |>, Nothing, "RawUsageData" -> { reported } ]
        |>
    ];

requestUsage // endDefinition;


(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*reportedTokenCounts*)

(* The token counts in a service's usage data, without those that it doesn't have. OpenAI's responses endpoint and Anthropic
   use "input_tokens", and chat completions (OpenAI, LLMKit and many other services) use "prompt_tokens". No token is
   counted twice: "Prompt" doesn't include the tokens that were written to the prompt cache or read from it, and
   "Completion" doesn't include reasoning. The services' own counts do, except for Anthropic's input tokens and xAI's
   completion tokens: *)
reportedTokenCounts // beginDefinition;

reportedTokenCounts[ usage_Association ] :=
    Module[ { input, output, cached, reasoning },
        input     = Lookup[ usage, { "prompt_tokens_details", "input_tokens_details" } ];
        input     = FirstCase[ input, _Association, <| |> ];
        output    = Lookup[ usage, { "completion_tokens_details", "output_tokens_details" } ];
        output    = FirstCase[ output, _Association, <| |> ];
        cached    = Total @ Cases[ Lookup[ input, { "cache_write_tokens", "cached_tokens" } ], _Integer ];
        reasoning = FirstCase[ Lookup[ output, { "reasoning_tokens", "thinking_tokens" } ], _Integer, 0 ];
        DeleteMissing @ <|
            "Prompt" -> FirstCase[
                { usage[ "prompt_tokens" ] - cached, usage[ "input_tokens" ] - cached },
                _Integer
            ],
            "Completion" -> FirstCase[
                {
                    (* xAI's "completion_tokens" doesn't include reasoning, but the total does: *)
                    usage[ "total_tokens" ] - usage[ "prompt_tokens" ] - reasoning,
                    usage[ "completion_tokens" ] - reasoning,
                    usage[ "output_tokens" ] - reasoning
                },
                _Integer
            ],
            "CacheWrite" -> FirstCase[
                { usage[ "cache_creation_input_tokens" ], input[ "cache_write_tokens" ] },
                _Integer
            ],
            "CacheRead" -> FirstCase[
                { usage[ "cache_read_input_tokens" ], input[ "cached_tokens" ] },
                _Integer
            ],
            "Reasoning" -> FirstCase[
                { output[ "reasoning_tokens" ], output[ "thinking_tokens" ] },
                _Integer
            ]
        |>
    ];

reportedTokenCounts // endDefinition;


(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*reportedUsage*)

(* Gives the usage data that the service reported for a request, or <| |>. LLMConnections only gives the prompt and
   completion tokens in processed chunks, so this comes from the raw response: *)
reportedUsage // beginDefinition;

(* The events of a streamed response. The raw chunks are joined, since a server-sent event can be split across them.
   Most events of a chat completion have "usage":null, so only the others are parsed: *)
reportedUsage[ events_List ] :=
    Module[ { text, lines },
        text  = StringJoin @ Cases[ events, KeyValuePattern[ "BodyChunk" -> chunk_String ] :> chunk ];
        lines = Select[ StringSplit[ text, "\n" ], StringContainsQ @ $$usageStart ];
        Association[
            eventUsage @ Quiet @ Developer`ReadRawJSONString @ StringDelete[ #, StartOfString ~~ "data:" ] & /@ lines
        ]
    ];

(* The result of a synchronous request: *)
reportedUsage[ KeyValuePattern[ "RawResponseWXF" -> wxf_ByteArray ] ] :=
    With[ { response = BinaryDeserialize @ wxf },
        eventUsage @ Lookup[ response, "Response", response ]
    ];

reportedUsage[ _ ] :=
    <| |>;

reportedUsage // endDefinition;

$$usageStart = "\"usage\"" ~~ WhitespaceCharacter... ~~ ":" ~~ WhitespaceCharacter... ~~ "{";


eventUsage // beginDefinition;
eventUsage[ KeyValuePattern[ "usage" -> usage_Association ] ] := usage;
(* The end of a response from the responses endpoint: *)
eventUsage[ KeyValuePattern[ "response" -> KeyValuePattern[ "usage" -> usage_Association ] ] ] := usage;
(* The start of a response from Anthropic, whose final output tokens are only in a later event: *)
eventUsage[ KeyValuePattern[ "message" -> KeyValuePattern[ "usage" -> usage_Association ] ] ] := KeyDrop[ usage, "output_tokens" ];
eventUsage[ _ ] := <| |>;
eventUsage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*applyTokenizer*)
applyTokenizer // beginDefinition;
applyTokenizer[ tokenizer_, content_String ] := applyTokenizer0[ tokenizer, content ];
applyTokenizer[ tokenizer_, content_? graphicsQ ] := applyTokenizer0[ tokenizer, content ];
applyTokenizer[ tokenizer_, content_List ] := Flatten[ applyTokenizer[ tokenizer, # ] & /@ content ];
(* Reasoning is encrypted, so it can't be counted locally: *)
applyTokenizer[ tokenizer_, KeyValuePattern[ "Type" -> "Reasoning" ] ] := { };
applyTokenizer[ tokenizer_, KeyValuePattern[ "Data" -> data_ ] ] := applyTokenizer0[ tokenizer, data ];
applyTokenizer // endDefinition;


applyTokenizer0 // beginDefinition;

applyTokenizer0[ tokenizer_, content_ ] :=
    Module[ { result, $retry },
        result = Quiet[ Check[ tokenizer @ content, $retry, NetEncoder::invencin ], NetEncoder::invencin ];
        If[ result === $retry,
            Pause[ 0.1 ];
            tokenizer @ content,
            result
        ]
    ];

applyTokenizer0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*messageContent*)
messageContent // beginDefinition;

messageContent[ "[Cell Excised]" ] := "";
messageContent[ content_String ] := content;
messageContent[ KeyValuePattern[ "Content" -> content_ ] ] := messageContent @ content;
messageContent[ KeyValuePattern @ { "Type" -> "Text"|"Image", "Data" -> content_ } ] := messageContent @ content;

messageContent[ content_List ] :=
    With[ { s = messageContent /@ content },
        StringRiffle[ s, "\n\n" ] /; AllTrue[ s, StringQ ]
    ];

messageContent[ content_ ] := content;

messageContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getCellMessageFunction*)
getCellMessageFunction // beginDefinition;
getCellMessageFunction[ as_ ] := checkedMessageFunction @ getProcessingFunction[ as, "CellToChatMessage" ];
getCellMessageFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkedMessageFunction*)
checkedMessageFunction // beginDefinition;

checkedMessageFunction[ CellToChatMessage ] :=
    CellToChatMessage;

checkedMessageFunction[ func_ ] :=
    checkedMessageFunction[ func, { ## } ] &;

checkedMessageFunction[ func_, { cell_, settings_ } ] :=
    Replace[
        func[ cell, settings ],
        {
            message_String? StringQ :> <| "Role" -> cellRole @ cell, "Content" -> message |>,
            Except[ $$validMessageResults ] :> CellToChatMessage[ cell, settings ] (* TODO: issue message here? *)
        }
    ];

checkedMessageFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeCurrentRole*)
makeCurrentRole // beginDefinition;

makeCurrentRole[ as_Association? AssociationQ ] :=
    makeCurrentRole[ as, as[ "BasePrompt" ], as[ "LLMEvaluator" ] ];

makeCurrentRole[ as_, base_, name_String ] :=
    With[ { persona = GetCachedPersonaData @ name },
        makeCurrentRole[ as, base, persona ] /; AssociationQ @ persona
    ];

makeCurrentRole[ as_, base_, persona_Association ] := withStaticBasePrompts[
    as,
    needsBasePrompt @ base;
    needsBasePrompt @ persona;
    <| "Role" -> "System", "Content" -> buildSystemPrompt @ Association[ as, KeyDrop[ persona, { "Skills", "Tools" } ] ] |>
];

makeCurrentRole[ as_, base_, _ ] := withStaticBasePrompts[
    as,
    needsBasePrompt @ base;
    <| "Role" -> "System", "Content" -> buildSystemPrompt @ as |>
];

makeCurrentRole // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*needsSettingsBasePrompts*)
(* Base prompt components that are determined by the settings rather than by the content of the conversation: *)
needsSettingsBasePrompts // beginDefinition;

needsSettingsBasePrompts[ settings_Association ] := (
    (* With prompt cache optimization, the model isn't asked for /retry (see PromptCache.wl): *)
    If[ settings[ "ToolMethod" ] === "Service" && ! promptCacheOptimizationQ @ settings,
        needsBasePrompt[ "ServiceToolCallRetry" ]
    ];
    If[ settings[ "AutoFormat" ], needsBasePrompt[ "Formatting" ] ];
    If[ discourageExtraToolCallsQ @ settings, needsBasePrompt[ "DiscourageExtraToolCalls" ] ];
    If[ toolCallLabelsPromptQ @ settings, needsBasePrompt[ "ToolCallLabels" ] ];
    If[ toolSelectedQ[ "WolframLanguageEvaluator" ], needsBasePrompt[ "WolframLanguageEvaluatorTool" ] ];
    (* With the notebook tools, the notebook context, NotebookReader and the tools show cells in the cell syntax: *)
    If[ notebookToolsSelectedQ[ ], needsBasePrompt[ "CellSyntax" ] ];
    (* Replaces the temporary message that is added after tool responses without prompt cache optimization: *)
    If[ toolCallRetryPromptQ @ settings, needsBasePrompt[ "ToolCallRetry" ] ];
    needsBasePrompt @ settings
);

needsSettingsBasePrompts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallLabelsPromptQ*)
(* Only tools with "LabelFunction" -> Automatic get labels from the model (see Tools/ToolCallLabels.wl): *)
toolCallLabelsPromptQ // beginDefinition;
toolCallLabelsPromptQ[ KeyValuePattern[ "ToolsEnabled" -> False ] ] := False;
toolCallLabelsPromptQ[ settings_Association ] := AnyTrue[ Values @ $selectedTools, labelledToolQ ];
toolCallLabelsPromptQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallRetryPromptQ*)
toolCallRetryPromptQ // beginDefinition;
toolCallRetryPromptQ[ KeyValuePattern[ "ToolsEnabled" -> False ] ] := False;
toolCallRetryPromptQ[ KeyValuePattern[ "Tools" -> { } ] ] := False;
toolCallRetryPromptQ[ settings_Association ] := promptCacheOptimizationQ @ settings && TrueQ @ settings[ "ToolCallRetryMessage" ];
toolCallRetryPromptQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*buildSystemPrompt*)
buildSystemPrompt // beginDefinition;

buildSystemPrompt[ as_Association ] := StringReplace[
    StringTrim @ TemplateApply[
        $promptTemplate,
        Select[
            <|
                "Pre"    -> getPrePrompt @ as,
                "Post"   -> getPostPrompt @ as,
                "Tools"  -> getToolPrompt @ as,
                "Skills" -> getSkillsPrompt @ as,
                "Group"  -> getGroupPrompt @ as,
                "Base"   -> "<base-prompt></base-prompt>"
            |>,
            StringQ
        ]
    ],
    Longest[ "\n\n".. ] -> "\n\n"
];

buildSystemPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getPrePrompt*)
getPrePrompt // beginDefinition;

getPrePrompt[ as_Association ] := toPromptString @ FirstCase[
    Unevaluated @ {
        as[ "LLMEvaluator", "ChatContextPreprompt" ],
        as[ "LLMEvaluator", "Pre" ],
        as[ "LLMEvaluator", "PromptTemplate" ],
        as[ "LLMEvaluator", "Prompts" ],
        as[ "ChatContextPreprompt" ],
        as[ "Pre" ],
        as[ "PromptTemplate" ],
        as[ "Prompts" ]
    },
    expr_ :> With[ { e = expr },
        e /; MatchQ[ e, _String | _TemplateObject | { (_String|_TemplateObject) ... } ]
    ]
];

getPrePrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getPostPrompt*)
getPostPrompt // beginDefinition;

getPostPrompt[ as_Association ] := toPromptString @ FirstCase[
    Unevaluated @ {
        as[ "LLMEvaluator", "ChatContextPostPrompt" ],
        as[ "LLMEvaluator", "Post" ],
        as[ "ChatContextPostPrompt" ],
        as[ "Post" ]
    },
    expr_ :> With[ { e = expr }, e /; MatchQ[ e, _String | _TemplateObject ] ]
];

getPostPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getToolPrompt*)
getToolPrompt // beginDefinition;

getToolPrompt[ KeyValuePattern[ "ToolsEnabled" -> False ] ] := "";
getToolPrompt[ KeyValuePattern[ "Tools" -> { } | None ] ] := "";

getToolPrompt[ settings_ ] := Enclose[
    Module[ { config, string },
        config = ConfirmMatch[ makeToolConfiguration @ settings, _System`LLMConfiguration ];
        ConfirmBy[ TemplateApply[ config[ "ToolPrompt" ], toolPromptData @ config[ "Data" ] ], StringQ ]
    ],
    throwInternalFailure[ getToolPrompt @ settings, ## ] &
];

getToolPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolPromptData*)
toolPromptData // beginDefinition;

(* What was this definition doing? It was causing template errors, so it's now disabled: *)
(* toolPromptData[ args: KeyValuePattern @ { "Tools" -> tools_List } ] :=
    Append[ args, "Tools" -> Replace[ tools, t_LLMTool :> TemplateVerbatim @ t, { 1 } ] ]; *)

toolPromptData[ expr_ ] := expr;

toolPromptData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getGroupPrompt*)
getGroupPrompt // beginDefinition;
getGroupPrompt[ as_Association ] := getGroupPrompt[ as, as[ "ChatGroupSettings", "Prompt" ] ];
getGroupPrompt[ as_, prompt_String ] := prompt;
getGroupPrompt[ as_, _ ] := Missing[ "NotAvailable" ];
getGroupPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toPromptString*)
toPromptString // beginDefinition;

toPromptString[ expr_ ] := Enclose[
    Module[ { prompt },
        prompt = ConfirmMatch[ toPromptString0 @ expr, _String|_Missing, "PromptString" ];
        If[ StringQ @ prompt, StringTrim @ prompt, prompt ]
    ],
    throwInternalFailure
];

toPromptString // endDefinition;


toPromptString0 // beginDefinition;
toPromptString0[ string_String ] := string;
toPromptString0[ template_TemplateObject ] := With[ { string = TemplateApply @ template }, string /; StringQ @ string ];
toPromptString0[ _Missing | Automatic | Inherited | None ] := Missing[ ];

toPromptString0[ prompts_List ] :=
    With[ { strings = DeleteMissing[ toPromptString0 /@ prompts ] },
        StringRiffle[
            DeleteCases[ StringTrim[ strings, ("\r"|"\n").. ], "" ],
            "\n\n"
        ] /; MatchQ[ strings, { ___String } ]
    ];

toPromptString0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeCurrentCellMessage*)
makeCurrentCellMessage // beginDefinition;

makeCurrentCellMessage[ settings_, { cells___, cell0_ } ] := Enclose[
    Module[ { modifiers, cell, role, content },
        { modifiers, cell } = ConfirmMatch[ extractModifiers @ cell0, { _, _ }, "Modifiers" ];
        role = ConfirmBy[ cellRole @ cell, StringQ, "CellRole" ];

        content = ConfirmBy[
            Block[ { $CurrentCell = True }, makeMessageContent[ cell, role, settings ] ],
            validContentQ,
            "Content"
        ];

        Flatten @ {
            expandModifierMessages[ settings, modifiers, { cells }, cell ],
            <| "Role" -> role, "Content" -> content |>
        }
    ],
    throwInternalFailure
];

makeCurrentCellMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeMessageContent*)
makeMessageContent // beginDefinition;

makeMessageContent[ cell_Cell, role_String, settings_ ] :=
    With[ { text = originalResponse[ cell, role, settings ] },
        (* The budget is Automatic outside of a chat, e.g. for SaveChat: *)
        stringTrimMiddle[ text, Replace[ $cellStringBudget, Automatic -> Infinity ] ] /;
            StringQ @ text && $cellStringBudget =!= 0
    ];

makeMessageContent[ cell_Cell, role_String, settings_ ] /; $multimodalMessages := Enclose[
    Module[ { string, roles },
        string = ConfirmBy[ cellToString @ cell, StringQ, "CellToString" ];
        roles = ConfirmMatch[ allowedMultimodalRoles @ settings, All | { ___String }, "Roles" ];
        If[ MatchQ[ roles, All | { ___, role, ___ } ],
            expandMultimodalString @ string,
            string
        ]
    ],
    throwInternalFailure
];

makeMessageContent[ cell_Cell, role_, settings_ ] :=
    cellToString @ cell;

makeMessageContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*originalResponse*)

(* With prompt cache optimization, a response is sent in later turns as the model wrote it, along with its tool calls and
   their results. The output cell has this text in its tagging rules (see makeReformattedCellTaggingRules), since its
   formatted content doesn't convert back to the same text. Like the text that is sent for earlier tool calls during a
   turn, it has links instead of images. *)
originalResponse // beginDefinition;

(* The model should see what the user changed in a response, so it's converted from its content (also with links instead
   of images). Chat outputs are written with GeneratedCell -> True, and the front end sets it to False when the user edits
   the text or code in them. Opening a tool call doesn't change it, and switching pages sets it to True again (see
   writePageContent in Actions.wl). A cell without the option counts as unedited: *)
originalResponse[ cell: Cell[ __, GeneratedCell -> False, ___ ], "Assistant", _? promptCacheOptimizationQ ] :=
    cellToString @ cell;

originalResponse[
    cell: Cell[ __, TaggingRules -> rules: KeyValuePattern[ "CellToStringData" -> text_String ], ___ ],
    "Assistant",
    settings_? promptCacheOptimizationQ
] /; lastPageQ @ Lookup[ rules, "PageData" ] := (
    (* In a new kernel, the signatures of the response's reasoning summaries are only in the formatted content, and
       converting it restores them (see reasoningBoxToString): *)
    If[ ! AllTrue[ reasoningIDs @ text, KeyExistsQ[ $reasoningData, # ] & ], cellToString @ cell ];
    (* Converting the cell would also add the instructions for expression URIs, which a restored chat doesn't have: *)
    needsExpressionURIRule @ text;
    text
);

originalResponse[ _Cell, _, _ ] := None;

originalResponse // endDefinition;


(* The tagging rules have the text of the last page of a paged output, so another page is converted from its content: *)
lastPageQ // beginDefinition;
lastPageQ[ KeyValuePattern @ { "PageCount" -> count_, "CurrentPage" -> page_ } ] := page === count;
lastPageQ[ _ ] := True;
lastPageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*allowedMultimodalRoles*)
allowedMultimodalRoles // beginDefinition;

(* The responses endpoint only accepts images in user messages. It rejects them in assistant messages (e.g. a plot in an
   earlier response) and in system messages: *)
allowedMultimodalRoles[ settings_Association? responsesRequestQ ] := { "User" };

allowedMultimodalRoles[ settings_ ] := allowedMultimodalRoles0 @ toModelName @ settings[ "Model" ];

allowedMultimodalRoles // endDefinition;


allowedMultimodalRoles0 // beginDefinition;

allowedMultimodalRoles0[ model_String ] := allowedMultimodalRoles0[ model ] =
    If[ StringContainsQ[ model, WordBoundary~~"gpt-4o"~~WordBoundary ],
        { "User" },
        All
    ];

allowedMultimodalRoles0[ _Missing ] := All;

allowedMultimodalRoles0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandMultimodalStrings*)
expandMultimodalString // beginDefinition;

expandMultimodalString[ string_String ] := expandMultimodalString[ string, Infinity ];

(* At most max images are attached, the first ones of the string. The other links stay as they are. A link's label
   can't hold another link ($$linkLabel), so a link that stays text doesn't take the links after it with it. The
   evaluator's hints are text: the links in them (e.g. the "ExpressionURI" hint) stay text, and get no second copy of
   an image that the output already attached: *)
expandMultimodalString[ string_String, max_ ] /; $multimodalMessages := Enclose[
    Module[ { split, joined, typed },

        split = Flatten @ StringSplit[
            string,
            {
                hints: Shortest[ "<system-hints>" ~~ __ ~~ "</system-hints>" ] :> hints,
                md: Shortest[ "MarkdownImageBox[\"" ~~ link: ("![" ~~ $$linkLabel ~~ "](" ~~ uri: $$graphicsURI ~~ ")") ~~ "\"]" ] /;
                    graphicsURIQ @ uri :> {
                        md,
                        ConfirmBy[ GetExpressionURI[ link, Tooltip -> False ], graphicsQ, "MarkdownImageBox" ]
                    },
                md: Shortest[ link: ("![" ~~ $$linkLabel ~~ "](" ~~ uri: $$graphicsURI ~~ ")") ] /; graphicsURIQ @ uri :> {
                    md,
                    ConfirmBy[ GetExpressionURI[ link, Tooltip -> False ], graphicsQ, "GetExpressionURI" ]
                }
            }
        ];

        split = Delete[ split, Drop[ Position[ split, Except[ _String ], { 1 }, Heads -> False ], UpTo @ max ] ];

        joined = Flatten @ Replace[ SplitBy[ split, StringQ ], s: { _String, ___ } :> StringJoin @ s, { 1 } ];
        typed  = ConfirmMatch[ inferMultimodalTypes @ joined, { ___? AssociationQ } | { ___? StringQ }, "Typed" ];
        Replace[ typed, { msg_String } :> msg ]
    ],
    throwInternalFailure[ expandMultimodalString[ string, max ], ## ] &
];

expandMultimodalString[ string_String, _ ] :=
    string;

expandMultimodalString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*inferMultimodalTypes*)
inferMultimodalTypes // beginDefinition;

inferMultimodalTypes[ content_List ] := Enclose[
    Module[ { typed },
        typed = ConfirmMatch[ inferMultimodalTypes0 @ content, { ___? AssociationQ }, "Typed" ];
        If[ MatchQ[ typed, { KeyValuePattern[ "Type" -> "Text" ] .. } ],
            ConfirmMatch[ Lookup[ typed, "Data" ], { __String }, "TextData" ],
            typed
        ]
    ],
    throwInternalFailure
];

inferMultimodalTypes // endDefinition;


(* TODO: add a way to control image detail and insert "Detail" -> "..." here when appropriate: *)
inferMultimodalTypes0 // beginDefinition;

inferMultimodalTypes0[ content_List ] :=
    inferMultimodalTypes0 /@ content;

inferMultimodalTypes0[ content_String ] :=
    <| "Type" -> "Text", "Data" -> content |>;

inferMultimodalTypes0[ content_? graphicsQ ] :=
    With[ { img = rasterize @ content },
        If[ image2DQ @ img,
            <| "Type" -> "Image", "Data" -> img |>,
            <| "Type" -> "Text" , "Data" -> MakeExpressionURI @ content |>
        ]
    ];

inferMultimodalTypes0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*graphicsURIQ*)
graphicsURIQ // beginDefinition;

(* An iconized graphic is not shown as an image, like other code: *)
graphicsURIQ[ uri_String ] := ! heldCodeURIQ @ uri && MatchQ[
    Lookup[ $attachments, StringDelete[ uri, StartOfString ~~ LetterCharacter.. ~~ "://" ] ],
    HoldComplete[ e_ ] /; graphicsQ @ Unevaluated @ e
];

graphicsURIQ // endDefinition;

(* The address of an image link: a scheme and the key of an attachment, or the key alone (older notebooks hold that
   for the image of a reply, which the formatter wrote without the scheme). A long output is cut in the middle
   (stringTrimMiddle), and an address that the cut went through, such as attachment://c ... ://content-xxxxx, is
   neither: its link stays text. An address that may hold anything would also make the match try every ")" after each
   "](" of the links before an image link. *)
$$graphicsURI = Repeated[ LetterCharacter.. ~~ "://", { 0, 1 } ] ~~ "content-" ~~ (LetterCharacter|DigitCharacter)..;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellToString*)
cellToString // beginDefinition;

(* Images, audio and video are links, without the boxes of other CellToString output (see $uriBoxWrappers): *)
cellToString[ cell_Cell ] := Block[
    {
        $uriBoxWrappers  = False,
        (* Code that the AI folded in a reply is given in full, unless it is long enough to be data from a link: *)
        $maxInlineLength = If[ MatchQ[ cell, Cell[ __, $$chatOutputStyle, ___ ] ], 5 * $maxInlineLength, $maxInlineLength ]
    },
    CellToString[
        cell,
        "ContentTypes"        -> If[ TrueQ @ $multimodalMessages, { "Text", "Image" }, Automatic ],
        "MaxCellStringLength" -> cellStringLimit @ cell
    ]
];

cellToString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellStringLimit*)
(* Chat messages are sent in full with prompt cache optimization (see chooseMaxCellStringLength), and so are other cells
   that the user wrote, but not what an evaluation has written to the notebook, which can be very long: *)
cellStringLimit // beginDefinition;
cellStringLimit[ _? evaluationOutputQ ] /; $cellStringBudget === Infinity := $initialCellStringBudget;
cellStringLimit[ _ ] := $cellStringBudget;
cellStringLimit // endDefinition;


$$evaluationOutputStyle = Alternatives[
    "Output", "Print", "PrintTemporary", "Echo", "EchoTiming", "EchoBefore", "EchoAfter", "Message", "MSG"
];

(* CellPrint sets the GeneratedCell option, e.g. for a generated "Text" cell. Chat outputs have it too: *)
evaluationOutputQ // beginDefinition;
evaluationOutputQ[ Cell[ __, $$chatOutputStyle, ___ ] ] := False;
evaluationOutputQ[ Cell[ __, $$evaluationOutputStyle, ___ ] ] := True;
evaluationOutputQ[ Cell[ __, GeneratedCell -> True, ___ ] ] := True;
evaluationOutputQ[ _ ] := False;
evaluationOutputQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*validContentQ*)
validContentQ[ string_String ] := StringQ @ string;
validContentQ[ content_List ] := AllTrue[ content, validContentPartQ ];
validContentQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*validContentPartQ*)
validContentPartQ[ _String? StringQ ] := True;
validContentPartQ[ _URL | _File     ] := True;
validContentPartQ[ _? graphicsQ     ] := True;
validContentPartQ[ KeyValuePattern[ "Type" -> _String ] ] := True;
validContentPartQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeCellMessage*)
makeCellMessage // beginDefinition;

makeCellMessage[ cell_Cell, settings_ ] :=
    With[ { role = cellRole @ cell },
        addOutputCellData[
            <|
                "Role"    -> role,
                "Content" -> makeMessageContent[ cell, role, settings  ]
            |>,
            cell
        ]
    ];

makeCellMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*addOutputCellData*)

(* Data in an output cell's tagging rules (see makeReformattedCellTaggingRules) that its message keeps. A saved chat has it
   too, and it's written to the cell again when the chat is restored (see outputCellData in ChatMessageToCell.wl).
   prepareMessagesForLLM removes it:
     - "WorkDurations": the time that each folded run of tool calls and thoughts took (see Formatting/WorkGroups.wl)
     - "Compaction": the summary of the conversation up to this response (see Compaction.wl) *)
$outputCellDataKeys = { "WorkDurations", "Compaction" };

addOutputCellData // beginDefinition;

addOutputCellData[ message_Association, Cell[ __, TaggingRules -> rules: KeyValuePattern @ { }, ___ ] ] :=
    addOutputCellData[ message, Association @ rules ];

addOutputCellData[ message_Association, rules_Association ] :=
    <| message, Select[ KeyTake[ rules, $outputCellDataKeys ], MatchQ[ { __ } | _Association ] ] |>;

addOutputCellData[ message_Association, _Cell ] := message;

addOutputCellData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cellRole*)
cellRole // beginDefinition;

cellRole[ cell_Cell ] :=
    With[ { role = $cellRole }, standardizeRole @ role /; StringQ @ role ];

cellRole[ Cell[
    __,
    TaggingRules -> KeyValuePattern[ "ChatNotebookSettings" -> KeyValuePattern[ "Role" -> role_String ] ],
    ___
] ] := standardizeRole @ role;

cellRole[ Cell[ _, styles__String, OptionsPattern[ ] ] ] :=
    FirstCase[ { styles }, style_ :> With[ { role = $styleRoles @ style }, role /; StringQ @ role ], "User" ];

cellRole[ Cell[ _, OptionsPattern[ ] ] ] := "User";

cellRole // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*standardizeRole*)
standardizeRole // beginDefinition;
standardizeRole[ role_String? StringQ ] := standardizeRole[ role ] = Capitalize @ role;
standardizeRole // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*mergeMessageData*)
mergeMessageData // beginDefinition;

(* Turn messages are not merged in the Anthropic requests of their own turn (see constructMessages), so the turn messages
   of earlier turns (see PromptCache.wl) are not merged either, and the next turn starts with the same content blocks: *)
mergeMessageData[ settings_Association? anthropicServiceQ, messages_List ] := Flatten[
    If[ promptCacheMessageQ @ First @ #, #, mergeMessageData @ # ] & /@ SplitBy[ messages, promptCacheMessageQ ]
];

mergeMessageData[ settings_Association, messages_List ] :=
    mergeMessageData @ messages;

mergeMessageData[ { sys: KeyValuePattern[ "Role" -> "System" ], rest___ } ] :=
    Flatten @ { sys, mergeMessageData0 @ { rest } };

mergeMessageData[ messages_List ] :=
    mergeMessageData0 @ messages;

mergeMessageData // endDefinition;

mergeMessageData0 // beginDefinition;
mergeMessageData0[ messages_List ] := Flatten[
    mergeMessages /@ SplitBy[ messages, { Lookup[ #, "Role" ], temporaryMessageQ @ #, Lookup[ #, "Compaction" ] } & ]
];
mergeMessageData0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*mergeOutgoingMessageData*)
mergeOutgoingMessageData // beginDefinition;

mergeOutgoingMessageData[ { sys: KeyValuePattern[ "Role" -> "System" ], rest___ } ] :=
    Flatten @ { sys, mergeOutgoingMessageData0 @ { rest } };

mergeOutgoingMessageData[ messages_List ] :=
    mergeOutgoingMessageData0 @ messages;

mergeOutgoingMessageData // endDefinition;

mergeOutgoingMessageData0 // beginDefinition;
mergeOutgoingMessageData0[ messages_List ] := Flatten[ mergeMessages /@ SplitBy[ messages, Lookup[ "Role" ] ] ];
mergeOutgoingMessageData0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*mergeMessages*)
mergeMessages // beginDefinition;

mergeMessages[ { } ] := Nothing;
mergeMessages[ { message_ } ] := message;
mergeMessages[ messages: { first_Association, __Association } ] := Enclose[
    Module[ { role, content, merged },
        role = ConfirmBy[ Lookup[ first, "Role" ], StringQ, "Role" ];

        content = Replace[
            Flatten @ Lookup[ messages, "Content" ],
            KeyValuePattern @ { "Type" -> "Text", "Data" -> s_String } :> s,
            { 1 }
        ];

        merged = ConfirmMatch[ mergeCodeBlocks @ content, { (_String|_Association)... }, "Merged" ];

        <| first, "Role" -> role, "Content" -> merged, mergePromptCacheKeys @ messages |>
    ],
    throwInternalFailure
];

mergeMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*mergeCodeBlocks*)
mergeCodeBlocks // beginDefinition;

mergeCodeBlocks[ content_List ] := Enclose[
    Module[ { split, joined },
        split = SplitBy[ content, StringQ ];
        joined = Replace[ split, s: { __String } :> mergeCodeBlocks @ StringRiffle[ s, "\n\n" ], { 1 } ];
        Flatten @ joined
    ],
    throwInternalFailure
];

(* Keyed by a hash, so that the cache doesn't keep the strings it was given. They include the notebook context of each
   assistant request: *)
mergeCodeBlocks[ string_String ] :=
    With[ { key = Hash @ string },
        Lookup[
            $mergedCodeBlocksCache,
            key,
            addToCache[ $mergedCodeBlocksCache, $maxMergedCodeBlocksCacheSize, key, mergeCodeBlocks0 @ string ]
        ]
    ];

mergeCodeBlocks // endDefinition;

(* The messages of the chat history are merged again for each request, so the cache has room for many more of them than
   a chat usually has: *)
$mergedCodeBlocksCache        = <| |>;
$maxMergedCodeBlocksCacheSize = 500;


mergeCodeBlocks0 // beginDefinition;

mergeCodeBlocks0[ string0_String ] := Enclose[
    Catch @ Module[ { string, split, strings },
        string = StringReplace[ string0, "```\n\n"~~("\n"..)~~"```" :> "```\n\n```" ];

        split = StringSplit[
            string,
            Shortest[ "```" ~~ lang: Except[ WhitespaceCharacter ]... ~~ "\n" ~~ code__ ~~ "\n```" ] :>
                codeBlock[ StringTrim @ lang, StringTrim @ code ]
        ];

        strings = Replace[
            FixedPoint[
                Replace[
                    { a___, codeBlock[ lang_, code1_ ], "\n\n", codeBlock[ lang_, code2_ ], b___ } :>
                        { a, codeBlock[ lang, code1<>"\n\n"<>code2 ], b }
                ],
                split
            ],
            codeBlock[ lang_, code_ ] :> "```"<>lang<>"\n"<>code<>"\n```",
            { 1 }
        ];

        ConfirmAssert[ AllTrue[ strings, StringQ ], "StringCheck" ];

        StringJoin @ strings
    ],
    throwInternalFailure
];

mergeCodeBlocks0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Prompt Repository Integration*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Functions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*promptFunctionCellQ*)
promptFunctionCellQ[ Cell[ boxes_, ___, "ChatInput", ___ ] ] := inlineFunctionReferenceBoxesQ @ boxes;
promptFunctionCellQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*inlineFunctionReferenceBoxesQ*)
inlineFunctionReferenceBoxesQ[ (BoxData|TextData)[ boxes_ ] ] := inlineFunctionReferenceBoxesQ @ boxes;
inlineFunctionReferenceBoxesQ[ { box_, ___ } ] := inlineFunctionReferenceBoxesQ @ box;
inlineFunctionReferenceBoxesQ[ Cell[ __, TaggingRules -> tags_, ___ ] ] := inlineFunctionReferenceBoxesQ @ tags;
inlineFunctionReferenceBoxesQ[ KeyValuePattern[ "PromptFunctionName" -> _String ] ] := True;
inlineFunctionReferenceBoxesQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makePromptFunctionMessages*)
makePromptFunctionMessages // beginDefinition;

makePromptFunctionMessages[ settings_, { cells___, cell0_ } ] := Enclose[
    Module[ { modifiers, cell, name, arguments, filled, prompt, string },
        (* Ensure Wolfram/LLMFunctions is installed and loaded before calling System`LLMPrompt[..] *)
        initTools[ ];

        { modifiers, cell } = ConfirmMatch[ extractModifiers @ cell0, { _, _ }, "Modifiers" ];
        name      = ConfirmBy[ extractPromptFunctionName @ cell, StringQ, "PromptFunctionName" ];
        arguments = ConfirmMatch[ extractPromptArguments @ cell, { ___String }, "PromptArguments" ];
        filled    = ConfirmMatch[ replaceArgumentTokens[ name, arguments, { cells, cell } ], { ___String }, "Tokens" ];
        prompt    = ConfirmMatch[ Quiet[ getLLMPrompt @ name, OptionValue::nodef ], _TemplateObject, "LLMPrompt" ];
        string    = ConfirmBy[ Quiet[ TemplateApply[ prompt, filled ], OptionValue::nodef ], StringQ, "TemplateApply" ];

        (* FIXME: handle named slots *)
        Flatten @ {
            expandModifierMessages[ settings, modifiers, { cells }, cell ],
            <| "Role" -> "User", "Content" -> string |>
        }
    ],
    throwInternalFailure[ makePromptFunctionMessages[ settings, { cells, cell0 } ], ## ] &
];

makePromptFunctionMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractPromptFunctionName*)
extractPromptFunctionName // beginDefinition;
extractPromptFunctionName[ Cell[ boxes_, ___, "ChatInput", ___ ] ] := extractPromptFunctionName @ boxes;
extractPromptFunctionName[ (BoxData|TextData)[ boxes_ ] ] := extractPromptFunctionName @ boxes;
extractPromptFunctionName[ { box_, ___ } ] := extractPromptFunctionName @ box;
extractPromptFunctionName[ Cell[ __, TaggingRules -> KeyValuePattern[ "PromptFunctionName" -> name_ ], ___ ] ] := name;
extractPromptFunctionName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Modifiers*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandModifierMessages*)
expandModifierMessages // beginDefinition;

expandModifierMessages[ settings_, modifiers_List, history_, cell_ ] :=
    expandModifierMessage[ settings, #, history, cell ] & /@ modifiers;

expandModifierMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandModifierMessage*)
expandModifierMessage // beginDefinition;

expandModifierMessage[ settings_, modifier_, { cells___ }, cell_ ] := Enclose[
    Module[ { name, arguments, filled, prompt, string, role },
        name      = ConfirmBy[ modifier[ "PromptModifierName" ], StringQ, "ModifierName" ];
        arguments = ConfirmMatch[ modifier[ "PromptArguments" ], { ___String }, "Arguments" ];
        filled    = ConfirmMatch[ replaceArgumentTokens[ name, arguments, { cells, cell } ], { ___String }, "Tokens" ];
        prompt    = ConfirmMatch[ Quiet[ getLLMPrompt @ name, OptionValue::nodef ], _TemplateObject, "LLMPrompt" ];
        string    = ConfirmBy[ Quiet[ TemplateApply[ prompt, filled ], OptionValue::nodef ], StringQ, "TemplateApply" ];
        role      = ConfirmBy[ modifierMessageRole @ settings, StringQ, "Role" ];
        <| "Role" -> role, "Content" -> string |>
    ],
    throwInternalFailure[ expandModifierMessage[ modifier, { cells }, cell ], ## ] &
];

expandModifierMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*modifierMessageRole*)
modifierMessageRole[ KeyValuePattern[ "Model" -> model_String ] ] :=
    If[ TrueQ @ StringStartsQ[ toModelName @ model, "gpt-3.5", IgnoreCase -> True ],
        "User",
        "System"
    ];

modifierMessageRole[ ___ ] := "System";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractModifiers*)
extractModifiers // beginDefinition;

extractModifiers[ cell: Cell[ _String, ___ ] ] := { { }, cell };
extractModifiers[ cell: Cell[ TextData[ _String ], ___ ] ] := { { }, cell };

extractModifiers[ Cell[ TextData[ text: { ___, $$inlineModifierCell, ___ } ], a___ ] ] := {
    Cases[ text, cell: $$inlineModifierCell :> extractModifier @ cell ],
    Cell[ TextData @ DeleteCases[ text, $$inlineModifierCell ], a ]
};

extractModifiers[ Cell[ TextData[ modifier: $$inlineModifierCell ], a___ ] ] := {
    { extractModifier @ modifier },
    Cell[ "", a ]
};

extractModifiers[ cell_Cell ] := { { }, cell };

extractModifiers // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractModifier*)
extractModifier // beginDefinition;
extractModifier[ Cell[ BoxData[ cell: Cell[ _, "InlineModifierReference", ___ ] ], ___ ] ] := extractModifier @ cell;
extractModifier[ Cell[ __, TaggingRules -> tags_, ___ ] ] := extractModifier @ tags;
extractModifier[ as: KeyValuePattern @ { "PromptModifierName" -> _String, "PromptArguments" -> _List } ] := as;
extractModifier // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Common*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getLLMPrompt*)
getLLMPrompt // beginDefinition;

getLLMPrompt[ name_String ] :=
    getLLMPrompt[
        name,
        Quiet[
            Check[
                Block[ { PrintTemporary }, getLLMPrompt0 @ name ],
                (* TODO: a dialog might be better since a message could be missed in the messages window *)
                throwFailure[ "ResourceNotFound", name ],
                ResourceObject::notfname
            ],
            { ResourceObject::notfname, OptionValue::nodef }
        ]
    ];

getLLMPrompt[ name_String, prompt: _TemplateObject|_String ] := prompt;

getLLMPrompt // endDefinition;


getLLMPrompt0 // beginDefinition;
getLLMPrompt0[ name_ ] := With[ { t = Quiet @ System`LLMPrompt[ "Prompt: "<>name ] }, t /; MatchQ[ t, _TemplateObject ] ];
getLLMPrompt0[ name_ ] := System`LLMPrompt @ name;
getLLMPrompt0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractPromptArguments*)
extractPromptArguments // beginDefinition;
extractPromptArguments[ Cell[ boxes_, ___, "ChatInput", ___ ] ] := extractPromptArguments @ boxes;
extractPromptArguments[ (BoxData|TextData)[ boxes_ ] ] := extractPromptArguments @ boxes;
extractPromptArguments[ { box_, ___ } ] := extractPromptArguments @ box;
extractPromptArguments[ Cell[ __, TaggingRules -> KeyValuePattern[ "PromptArguments" -> args_ ], ___ ] ] := args;
extractPromptArguments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*replaceArgumentTokens*)
replaceArgumentTokens // beginDefinition;

replaceArgumentTokens[ name_String, args_List, { cells___, cell_ } ] :=
    Module[ { tokens, rules, arguments },
        tokens = Cases[ Union @ args, $$promptArgumentToken ];
        rules = AssociationMap[ argumentTokenToString[ #, name, { cells, cell } ] &, tokens ];
        arguments = Replace[ args, rules, { 1 } ];
        arguments
    ];

replaceArgumentTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*argumentTokenToString*)
argumentTokenToString // beginDefinition;

argumentTokenToString[
    ">",
    name_,
    {
        ___,
        Cell[
            TextData @ { ___, Cell[ __, TaggingRules -> KeyValuePattern[ "PromptFunctionName" -> name_ ], ___ ], a___ },
            "ChatInput",
            b___
        ]
    }
] := cellToString @ Cell[ TextData @ { a }, "ChatInput", b ];

argumentTokenToString[
    ">",
    name_,
    {
        ___,
        Cell[
            TextData @ Cell[ __, TaggingRules -> KeyValuePattern[ "PromptFunctionName" -> name_ ], ___ ],
            "ChatInput",
            ___
        ]
    }
] := "";

argumentTokenToString[ "^", name_, { ___, cell_, _ } ] := cellToString @ cell;

argumentTokenToString[ "^^", name_, { history___, _ } ] := StringRiffle[ cellToString /@ { history }, "\n\n" ];

argumentTokenToString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tokenization*)
$tokenizer := cachedTokenizer[ "gpt-4o" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getTokenizerName*)
getTokenizerName // beginDefinition;

getTokenizerName[ KeyValuePattern[ "TokenizerName"|"Tokenizer" -> name_String ] ] :=
    tokenizerName @ name;

getTokenizerName[ KeyValuePattern[ "Tokenizer" -> Except[ $$unspecified ] ] ] :=
    "Custom";

getTokenizerName[ KeyValuePattern[ "Model" -> model_ ] ] :=
    With[ { name = tokenizerName @ toModelName @ model },
        If[ MemberQ[ $cachedTokenizerNames, name ],
            name,
            $fallbackTokenizer
        ]
    ];

getTokenizerName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getTokenizer*)
getTokenizer // beginDefinition;
getTokenizer[ KeyValuePattern[ "Tokenizer" -> tokenizer: Except[ $$unspecified ] ] ] := tokenizer;
getTokenizer[ KeyValuePattern[ "TokenizerName" -> name_String ] ] := cachedTokenizer @ name;
getTokenizer[ KeyValuePattern[ "Model" -> model_ ] ] := cachedTokenizer @ toModelName @ model;
getTokenizer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cachedTokenizer*)
cachedTokenizer // beginDefinition;

cachedTokenizer[ All ] :=
    AssociationMap[ cachedTokenizer, $cachedTokenizerNames ];

cachedTokenizer[ id_String ] :=
    With[ { tokenizer = $cachedTokenizers[ tokenizerName @ toModelName @ id ] },
        tokenizer /; ! MatchQ[ tokenizer, $$unspecified ]
    ];

cachedTokenizer[ id_String ] := Enclose[
    Module[ { name, tokenizer },
        name      = ConfirmBy[ tokenizerName @ toModelName @ id, StringQ, "Name" ];
        tokenizer = LogChatTiming @ findTokenizer @ name;
        If[ MissingQ @ tokenizer,
            (* Fallback to the GPT-2 tokenizer: *)
            tokenizer = ConfirmMatch[ $cachedTokenizers[ "generic" ], Except[ $$unspecified ], "GPT2Tokenizer" ];
            If[ TrueQ @ Wolfram`ChatbookInternal`$BuildingMX,
                tokenizer, (* Avoid caching fallback values into MX definitions *)
                cacheTokenizer[ name, tokenizer ]
            ],
            cacheTokenizer[ name, ConfirmMatch[ tokenizer, Except[ $$unspecified ], "Tokenizer" ] ]
        ]
    ],
    throwInternalFailure
];

cachedTokenizer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cacheTokenizer*)
cacheTokenizer // beginDefinition;

cacheTokenizer[ name_String, tokenizer: Except[ $$unspecified ] ] := (
    $cachedTokenizerNames = Union[ $cachedTokenizerNames, { name } ];
    $cachedTokenizers[ name ] = tokenizer
);

cacheTokenizer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*findTokenizer*)
findTokenizer // beginDefinition;

findTokenizer[ model_String ] := Enclose[
    Catch @ Module[ { dir, file, tokenizer },

        dir = ConfirmBy[ $tokenizerDirectory, StringQ, "Directory" ];
        file = FileNameJoin @ { dir, model<>".wxf" };

        tokenizer = If[ FileExistsQ @ file,
                        LogChatTiming[ Developer`ReadWXFFile @ file, "ReadTokenizerFile" ],
                        findTokenizer0 @ model
                    ];

        If[ MissingQ @ tokenizer, Throw @ tokenizer ];

        ConfirmMatch[ LogChatTiming[ tokenizer[ "test" ], "TokenizerTest" ], _List, "TokenizerTest" ];

        tokenizer
    ],
    throwInternalFailure
];

findTokenizer // endDefinition;


findTokenizer0 // beginDefinition;

findTokenizer0[ "gpt-4o-text" ] :=
    With[ { tokenizer = findTokenizer[ "gpt-4o" ] },
        tokenizer /; ! MissingQ @ tokenizer
    ];

findTokenizer0[ model_String ] := Enclose[
    Quiet @ Module[ { name, tokenizer },
        initTools[ ];
        Quiet @ needsPackage[ "Wolfram`LLMFunctions`Utilities`Tokenization`" ];
        name      = ConfirmBy[ tokens`FindTokenizer @ model, StringQ, "Name" ];
        tokenizer = ConfirmMatch[ tokens`LLMTokenizer[ Method -> name ], Except[ _tokens`LLMTokenizer ], "Tokenizer" ];
        ConfirmMatch[ tokenizer[ "test" ], _List, "TokenizerTest" ];
        tokenizer
    ],
    Missing[ "NotFound" ] &
];

findTokenizer0 // endDefinition;


$tokenizerDirectory := $tokenizerDirectory = FileNameJoin @ { $thisPaclet[ "Location" ], "Assets", "Tokenizers" };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Pre-cached small tokenizer functions*)
$cachedTokenizers[ "chat-bison"   ] = ToCharacterCode[ #, "UTF8" ] &;
$cachedTokenizers[ "gpt-4-vision" ] = If[ graphicsQ @ #, gpt4ImageTokenizer, textTokenizer[ "gpt-4" ] ][ # ] &;
$cachedTokenizers[ "gpt-4o"       ] = If[ graphicsQ @ #, gpt4ImageTokenizer, textTokenizer[ "gpt-4o-text" ] ][ # ] &;
$cachedTokenizers[ "claude-3"     ] = If[ graphicsQ @ #, claude3ImageTokenizer, textTokenizer[ "claude" ] ][ # ] &;
$cachedTokenizers[ "generic"      ] = If[ graphicsQ @ #, { }, textTokenizer[ "gpt-2" ][ # ] ] &;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*textTokenizer*)
(* The tokenizer that the tokenizers above use for text: an estimate of the token count by default (see
   estimatedTokenizer), or the named tokenizer when $estimateTokenCounts is False. The tokenizers that are not listed
   above (e.g. "gpt-4o-text" or "gpt-4") always count exactly. *)
textTokenizer // beginDefinition;
textTokenizer[ name_String ] := If[ TrueQ @ $estimateTokenCounts, estimatedTokenizer, cachedTokenizer @ name ];
textTokenizer // endDefinition;

$estimateTokenCounts = True;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Token Count Estimates*)
(*
    Counting tokens exactly needs a NetEncoder whose first use takes about a second in each session, and the
    tokenizers that we have are not the ones of the current models anyway. Token counts are only used to keep requests
    within the context window, so an estimate that doesn't undercount is enough.

    The estimate is a weighted sum of character statistics. The weights were fitted so that the estimate is rarely
    below the larger of the gpt-4o and claude tokenizer counts, on source code (WL and other languages), markdown,
    documentation snippets, notebook expressions, JSON, numbers, base64, and prose in several languages. Compared to
    the gpt-4o count, it is about 1.1-1.3 times as high for English text and code, 1.4-1.8 times for German, French,
    Spanish, Chinese, Japanese and Korean, and 4.5-6 times for Greek, Cyrillic and Arabic text (for which the claude
    tokenizer gives three to five times as many tokens as gpt-4o). Short strings are also overcounted more. A single
    English text or piece of code of a few thousand characters is rarely below the gpt-4o count, and then by at most
    about 12%. Long runs of lowercase letters that aren't words (e.g. DNA sequences) are an exception: they can be
    counted two to three times too low. It takes about 0.4 microseconds per character.
*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*estimatedTokenizer*)
(* Tokenizers give a list of tokens, of which only the length is used: *)
estimatedTokenizer // beginDefinition;
estimatedTokenizer[ text_String ] := ConstantArray[ 0, estimateTokenCount @ text ];
estimatedTokenizer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*estimateTokenCount*)
estimateTokenCount // beginDefinition;
estimateTokenCount[ "" ] := 0;
estimateTokenCount[ text_String ] := Ceiling[ $tokenEstimateWeights . tokenEstimateFeatures @ text ];
estimateTokenCount // endDefinition;

(* The weights of the counts that tokenEstimateFeatures gives, in the same order: *)
$tokenEstimateWeights = {
    0.35, (* words that follow a space *)
    2.25, (* other words *)
    1.1,  (* uppercase letters that follow a lowercase letter *)
    0.15, (* lowercase letters after the first six letters of a word *)
    0.6,  (* uppercase letters inside a word *)
    1.25, (* numbers *)
    0.4,  (* digits *)
    1.05, (* runs of spaces *)
    0.02, (* spaces *)
    0.85, (* newlines and tabs *)
    0.2,  (* ASCII punctuation *)
    5.0,  (* control characters and characters from U+0080 to U+036F (accented Latin letters, symbols) *)
    2.0,  (* characters from U+0370 to U+07FF (Greek, Cyrillic, Armenian, Hebrew, Arabic) *)
    1.85  (* characters above U+07FF *)
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*tokenEstimateFeatures*)
(* Everything here is arithmetic on packed arrays of the length of the text, so that long texts are counted quickly.
   A "word" is a run of ASCII letters, and uppercase after lowercase (as in "ListPlot") starts a new part of it. *)
tokenEstimateFeatures // beginDefinition;

tokenEstimateFeatures[ text_String ] :=
    Module[
        {
            codes, n, class, previous, lower, upper, letter, digit, space,
            afterLower, afterLetter, afterDigit, afterSpace, starts, position
        },

        codes = ToCharacterCode @ text;
        n     = Length @ codes;

        (* The class of each character (see $characterClasses), and of the character before it: *)
        class    = $characterClasses[[ Clip[ codes, { 0, 127 } ] + 1 ]];
        class    = class + UnitStep[ codes - 880 ] + UnitStep[ codes - 2048 ];
        previous = Prepend[ Most @ class, 0 ];

        lower  = characterClassQ[ class, 1 ];
        upper  = characterClassQ[ class, 2 ];
        letter = lower + upper;
        digit  = characterClassQ[ class, 3 ];
        space  = characterClassQ[ class, 4 ];

        afterLower  = characterClassQ[ previous, 1 ];
        afterLetter = afterLower + characterClassQ[ previous, 2 ];
        afterDigit  = characterClassQ[ previous, 3 ];
        afterSpace  = characterClassQ[ previous, 4 ];

        (* The position of each letter in its part of a word (0 for the first one): *)
        starts = Unitize[ (1 - letter) + letter * (1 - afterLetter) + upper * afterLower ];
        starts[[ 1 ]] = 1;
        position = Range @ n - Pick[ Range @ n, starts, 1 ][[ Accumulate @ starts ]];

        {
            Total[ letter * afterSpace ],
            Total[ letter * (1 - afterLetter) * (1 - afterSpace) ],
            Total[ upper * afterLower ],
            Total[ lower * UnitStep[ position - 6 ] ],
            Total[ upper * afterLetter * (1 - afterLower) ],
            Total[ digit * (1 - afterDigit) ],
            Total @ digit,
            Total[ space * (1 - afterSpace) ],
            Total @ space,
            Total @ characterClassQ[ class, 5 ],
            Total @ characterClassQ[ class, 6 ],
            Total @ characterClassQ[ class, 7 ],
            Total @ characterClassQ[ class, 8 ],
            Total @ characterClassQ[ class, 9 ]
        }
    ];

tokenEstimateFeatures // endDefinition;

(* 1 where a character has the given class, and 0 elsewhere: *)
characterClassQ // beginDefinition;
characterClassQ[ class_List, k_Integer ] := 1 - Unitize[ class - k ];
characterClassQ // endDefinition;

(* The classes of the ASCII characters: 1 lowercase letter, 2 uppercase letter, 3 digit, 4 space, 5 newline or tab,
   6 punctuation, 7 control character. Characters from U+0080 to U+036F also get class 7 (as DEL does, which Clip
   maps them to), characters from U+0370 to U+07FF class 8, and higher ones class 9. *)
$characterClasses = Developer`ToPackedArray @ Table[
    Which[
        97 <= c <= 122, 1,
        65 <= c <= 90, 2,
        48 <= c <= 57, 3,
        c === 32, 4,
        MemberQ[ { 9, 10, 13 }, c ], 5,
        33 <= c <= 126, 6,
        True, 7
    ],
    { c, 0, 127 }
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*tokenizerName*)
tokenizerName // beginDefinition;

tokenizerName[ "gpt-4-turbo-preview" ] = "gpt-4";
tokenizerName[ "gpt-4-turbo"         ] = "gpt-4-vision";

tokenizerName[ name_String ] :=
    SelectFirst[
        ReverseSortBy[ $cachedTokenizerNames, StringLength ],
        StringContainsQ[ name, #, IgnoreCase -> True ] &,
        name
    ];

tokenizerName[ Automatic ] := tokenizerName[ "gpt-4o" ];

tokenizerName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*GPT-4 Vision Image Tokenizer *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resizeMultimodalImage*)
resizeMultimodalImage // beginDefinition;

(* Not cached, since the token counts and image URIs that are made from the resized image have their own caches: *)
resizeMultimodalImage[ image0_ ] := Enclose[
    Module[ { image, dimensions, max, small },
        image = ConfirmBy[ If[ image2DQ @ image0, image0, rasterize @ image0 ], image2DQ, "Image" ];
        dimensions = ConfirmMatch[ ImageDimensions @ image, { _Integer, _Integer }, "Dimensions" ];
        max = ConfirmMatch[ $maxMMImageSize, _Integer? Positive, "MaxSize" ];
        small = ConfirmMatch[ AllTrue[ dimensions, LessThan @ max ], True|False, "Small" ];
        ConfirmBy[ If[ small, image, ImageResize[ image, { UpTo @ max, UpTo @ max } ] ], ImageQ, "Resized" ]
    ],
    throwInternalFailure[ resizeMultimodalImage @ image0, ## ] &
];

resizeMultimodalImage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*gpt4ImageTokenizer*)
gpt4ImageTokenizer // beginDefinition;
gpt4ImageTokenizer[ image_ ] := gpt4ImageTokenizer[ image, gpt4ImageTokenCount @ image ];
gpt4ImageTokenizer[ image_, count: $$size ] := ConstantArray[ 0, count ]; (* TODO: just a placeholder for counting *)
gpt4ImageTokenizer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*claude3ImageTokenizer*)
claude3ImageTokenizer // beginDefinition;
claude3ImageTokenizer[ image_ ] := claude3ImageTokenizer[ image, claude3ImageTokenCount @ image ];
claude3ImageTokenizer[ image_, count: $$size ] := ConstantArray[ 0, count ]; (* TODO: just a placeholder for counting *)
claude3ImageTokenizer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*gpt4ImageTokenCount*)
gpt4ImageTokenCount // beginDefinition;

gpt4ImageTokenCount[ image_ ] :=
    With[ { key = imageTokenCountKey @ image },
        Lookup[ $gpt4ImageTokenCountCache, Key @ key, gpt4ImageTokenCount[ key, gpt4ImageTokenCount0 @ image ] ]
    ];

gpt4ImageTokenCount[ key_, count: $$size ] :=
    addToCache[ $gpt4ImageTokenCountCache, $maxImageTokenCountCacheSize, key, count ];

gpt4ImageTokenCount // endDefinition;

$gpt4ImageTokenCountCache    = <| |>;
$maxImageTokenCountCacheSize = 500;


gpt4ImageTokenCount0 // beginDefinition;
gpt4ImageTokenCount0[ image_ ] := gpt4ImageTokenCount0[ image, resizeMultimodalImage @ image ];
gpt4ImageTokenCount0[ image_, resized: $$image ] := gpt4ImageTokenCount0[ image, ImageDimensions @ resized ];
gpt4ImageTokenCount0[ image_, { w_, h_ } ] := gpt4ImageTokenCount0[ w, h ];
gpt4ImageTokenCount0[ w_Integer, h_Integer ] := 85 + 170 * Ceiling[ h / 512 ] * Ceiling[ w / 512 ];
gpt4ImageTokenCount0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*claude3ImageTokenCount*)
claude3ImageTokenCount // beginDefinition;

claude3ImageTokenCount[ image_ ] :=
    With[ { key = imageTokenCountKey @ image },
        Lookup[
            $claude3ImageTokenCountCache,
            Key @ key,
            claude3ImageTokenCount[ key, claude3ImageTokenCount0 @ image ]
        ]
    ];

claude3ImageTokenCount[ key_, count: $$size ] :=
    addToCache[ $claude3ImageTokenCountCache, $maxImageTokenCountCacheSize, key, count ];

claude3ImageTokenCount // endDefinition;

$claude3ImageTokenCountCache = <| |>;


claude3ImageTokenCount0 // beginDefinition;
claude3ImageTokenCount0[ image_ ] := claude3ImageTokenCount0[ image, resizeMultimodalImage @ image ];
claude3ImageTokenCount0[ image_, resized: $$image ] := claude3ImageTokenCount0[ image, ImageDimensions @ resized ];
claude3ImageTokenCount0[ image_, { w_, h_ } ] := claude3ImageTokenCount0[ w, h ];
claude3ImageTokenCount0[ w_Integer, h_Integer ] := Ceiling[ (w * h) / 750 ];
claude3ImageTokenCount0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*imageTokenCountKey*)
imageTokenCountKey // beginDefinition;

(* The token count of an image only depends on its dimensions. They make a much cheaper key than a hash: the first Hash
   of an image reads all of its pixels, and the images of a chat are new Image expressions in every request (they are
   stored unevaluated in $attachments). Other graphics are keyed by a hash, so that the caches don't keep them: *)
imageTokenCountKey[ image_? image2DQ ] := ImageDimensions @ image;
imageTokenCountKey[ gfx_ ] := Hash @ gfx;

imageTokenCountKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Message Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolMessageQ*)
toolMessageQ // beginDefinition;
toolMessageQ[ KeyValuePattern[ "ToolRequest"|"ToolResponse" -> True ] ] := True;
toolMessageQ[ KeyValuePattern[ "Metadata" -> meta_Association ] ] := toolMessageQ @ meta;
toolMessageQ[ _ ] := False;
toolMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*temporaryMessageQ*)
temporaryMessageQ // beginDefinition;
temporaryMessageQ[ KeyValuePattern[ "Temporary" -> True ] ] := True;
temporaryMessageQ[ KeyValuePattern[ "Metadata" -> meta_Association ] ] := temporaryMessageQ @ meta;
temporaryMessageQ[ _ ] := False;
temporaryMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];
