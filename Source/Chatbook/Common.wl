(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Common`" ];

System`HoldCompleteForm;

(* :!CodeAnalysis::BeginBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Symbols defined in this file*)
`$mxFlag;
`$closedChatCellOptions;
`$cloudNotebooks;
`$playerFrontEnd;
`$debug;
`$maxChatCells;
`$thisPaclet;
`$debugData;
`$settingsData;
`$chatIndicatorSymbol;
`$chatDelimiterStyles;
`$chatIgnoredStyles;
`$chatInputStyles;
`$chatOutputStyles;
`$excludeHistoryStyles;
`$$chatDelimiterStyle;
`$$chatIgnoredStyle;
`$$chatInputStyle;
`$$chatOutputStyle;
`$$excludeHistoryStyle;

`$$serviceCaller;
`$$cloudObject;
`$$optionsSequence;
`$$size;
`$$textData;
`$$textDataList;
`$$graphics;
`$$unspecified;
`$$feObj;
`$$progressIndicator;
`$$template;
`$$complex;
`$$integer;
`$$rational;
`$$real;
`$$string;
`$$symbol;
`$$atomic;
`$$image;

`$$messageContent;
`$$chatMessage;
`$$chatMessages;
`$$thinkTagAttributes;
`$$linkLabel;
`wordsPattern;

`tr;
`trRaw;
`trTemplate;
`trPaclet;

`$catching;
`$catchTopTag;
`beginDefinition;
`catchAlways;
`catchHandled;
`catchMine;
`catchQuiet;
`catchTop;
`catchTopAs;
`cloudShrinkToFit;
`endDefinition;
`endExportedDefinition;
`importResourceFunction;
`lineWrap;
`messageFailure;
`messagePrint;
`needsPackage;
`setServiceCaller;
`throwFailure;
`throwInternalFailure;
`throwMessageDialog;
`throwTop;

`templateBox;
`$templateBoxDisplayFunctions;
`chatbookExpression;
`chatbookIcon;
`fancyTooltip;
`inlineTemplateBox;
`inlineTemplateBoxes;
`sufficientVersionQ;
`insufficientVersionQ;
`allowExternalLLMConnectivityQ;
`allowInternetQ;
`llmRequestsAllowedQ;
`llmRequestsBlockedFailure;
`addToCache;
`addToMXInitialization;
`mxInitialize;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Symbols defined elsewhere in the paclet*)
Get[ "Wolfram`Chatbook`CommonSymbols`" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Begin Private Context*)
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Config*)
$cloudNotebooks := TrueQ @ CloudSystem`$CloudNotebooks;

(* Wolfram Player (but not Player Pro) does not allow chat. The front end does not change, so the answer is cached once
   there is one (delayed, so building the MX file does not save it). *)
$playerFrontEnd := If[ TrueQ @ $Notebooks && ! $cloudNotebooks,
    $playerFrontEnd = MathLink`CallFrontEnd @ FrontEnd`Value @ FEPrivate`Runtime`CurrentEnvironment[ ][ "Name" ] === "Player",
    False
];

$chatIndicatorSymbol  = "\|01f4ac";
$defaultAppName       = "Default";

$chatDelimiterStyles  = { "ChatBlockDivider", "ChatDelimiter", "ExcludedChatDelimiter" };
$chatIgnoredStyles    = { "ChatExcluded" };
$chatInputStyles      = { "ChatInput", "SideChat", "ChatQuery", "ChatSystemInput", "NotebookAssistant`Sidebar`ChatInput" };
$chatOutputStyles     = { "ChatOutput", "AssistantOutput", "AssistantOutputWarning", "AssistantOutputError", "NotebookAssistant`Sidebar`ChatOutput" };
$excludeHistoryStyles = { "SideChat" };

$maxChatCells := OptionValue[ CreateChatNotebook, "ChatHistoryLength" ];

$closedChatCellOptions :=
    If[ TrueQ @ $cloudNotebooks,
        Sequence @@ { },
        Sequence @@ { CellMargins -> -2, CellOpen -> False, CellFrame -> 0, ShowCellBracket -> False }
    ];

(* Delayed so that loading the MX file gives False: $BuildingMX is only set while building it and isn't saved in it *)
$mxFlag := TrueQ @ Wolfram`ChatbookInternal`$BuildingMX;
$resourceFunctionContext = "Wolfram`Chatbook`ResourceFunctions`";

$resourceVersions = <|
    "AssociationKeyDeflatten" -> "1.0.0",
    "ClickToCopy"             -> "1.0.0",
    "GPTTokenizer"            -> "1.1.0",
    "MessageFailure"          -> "1.0.1",
    "ReplaceContext"          -> "1.0.0",
    "ResourceFunctionMessage" -> "2.1.1",
    "SelectByCurrentValue"    -> "1.0.1"
|>;

$LastChatbookFailure     = None;
$LastChatbookFailureText = None;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Basic Argument Patterns*)
$$optionsSequence   = (Rule|RuleDelayed)[ _Symbol|_String, _ ] ...;
$$size              = Infinity | (_Real|_Integer)? NonNegative;
$$unspecified       = _Missing | Automatic | Inherited;
$$feObj             = _FrontEndObject | $FrontEndSession | _NotebookObject | _CellObject | _BoxObject;
$$progressIndicator = _ProgressIndicator | _Deploy | _Progress`ProgressDump`ProgressPanelGUI;
$$template          = _String|_TemplateObject|_TemplateExpression|_TemplateSequence;
$$serviceCaller     = _String? StringQ | { ___String? StringQ };
$$cloudObject       = HoldPattern[ _CloudObject ];

(* Helper functions for held pattern tests: *)
u[ f_ ] := Function[ Null, f @ Unevaluated @ #, HoldAllComplete ];
pt[ patt_, f_ ] := PatternTest[ patt, Evaluate @ u @ f ];

(* Atomic expressions (not including raw objects like Association etc): *)
$$complex  = pt[ _Complex , AtomQ             ];
$$integer  = pt[ _Integer , IntegerQ          ];
$$rational = pt[ _Rational, AtomQ             ];
$$real     = pt[ _Real    , Developer`RealQ   ];
$$string   = pt[ _String  , StringQ           ];
$$symbol   = pt[ _Symbol  , Developer`SymbolQ ];
$$atomic   = $$complex | $$integer | $$rational | $$real | $$string | $$symbol;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Style Patterns*)
cellStylePattern // beginDefinition;
cellStylePattern[ { styles__String } ] := styles | { ___, Alternatives @ styles , ___ };
cellStylePattern // endDefinition;

$$chatDelimiterStyle  = cellStylePattern @ $chatDelimiterStyles ;
$$chatIgnoredStyle    = cellStylePattern @ $chatIgnoredStyles;
$$chatInputStyle      = cellStylePattern @ $chatInputStyles;
$$chatOutputStyle     = cellStylePattern @ $chatOutputStyles;
$$excludeHistoryStyle = cellStylePattern @ $excludeHistoryStyles;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Text Data*)
$$textDataItem        = (_String|_Cell|_StyleBox|_ButtonBox);
$$textDataList        = { $$textDataItem... };
$$textData            = $$textDataItem | $$textDataList;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Graphics*)
$$graphics = _? graphicsQ;
$$image    = HoldPattern[ _Image? image2DQ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Chat Messages*)
$$messageRole         = "System"|"Assistant"|"User"|"Tool";
$$messageContentData  = KeyValuePattern @ { "Type" -> "Text"|"Image", "Data" -> _ } | $$string | $$graphics;
$$messageContent      = $$messageContentData | { $$messageContentData... };
$$chatMessage         = KeyValuePattern @ { "Role" -> $$messageRole, "Content" -> $$messageContent };
$$chatMessages        = { $$chatMessage... };

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Reasoning*)

(* Attributes in an opening think tag, e.g. the " type='summary' id='...'" in <think type='summary' id='...'>: *)
$$thinkTagAttributes = WhitespaceCharacter ~~ Except[ ">" | "<" ]...;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Image Links*)

(* The label of an image link: the shortest text without "![", which can have any brackets. Without "![", a stray "!["
   in the text can't take the text up to the next link, and the search for a label from a "![" that isn't a link stops
   at the next "![": *)
$$linkLabel = RegularExpression[ "(?:(?!!\\[)[\\s\\S])*?" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Misc*)
wordsPattern[ words_ ] := _String? (containsWordsQ @ words);

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Messages*)
KeyValueMap[ Function[ MessageName[ Chatbook, #1 ] = #2 ], <|
    "APIKeyOrganizationID"            -> "The value specified for the API key appears to be an organization ID instead of an API key. Visit `1` to manage your API keys.",
    "BadResponseMessage"              -> "`1`",
    "ChannelFrameworkError"           -> "The channel framework is currently unavailable, please try installing from URL instead or try again later.",
    "ChatObjectNotAvailable"          -> "The chat object for this cell is no longer available.",
    "ConnectionFailure"               -> "Server connection failure: `1`. Please try again later.",
    "ConnectionFailure2"              -> "Could not get a valid response from the server: `1`. Please try again later.",
    "ExpectedInstallableResourceType" -> "Expected a resource of type `1` instead of `2`.",
    "ExternalLLMConnectivityDisabled" -> "AI features have been disabled. \[RightGuillemet]",
    "IntegratedServiceError"          -> "The `1` service returned an error: `2`",
    "IntegratedServiceUnavailable"    -> "The `1` service is currently not available. Please try again in a few minutes.",
    "Internal"                        -> "An unexpected error occurred. `1`",
    "InternetDisabled"                -> "Internet access is not allowed. To allow it, set $AllowInternet = True.",
    "InvalidAPIKey"                   -> "Invalid value for API key: `1`",
    "InvalidArguments"                -> "Invalid arguments given for `1` in `2`.",
    "InvalidConversionRules"          -> "`1` is neither a list of replacement rules nor a valid dispatch table, and so cannot be used for replacing.",
    "InvalidExpressionURI"            -> "The string \"`1`\" is not a valid expression URI.",
    "InvalidFrontEndScope"            -> "The value `1` is not a valid scope for `2`.",
    "InvalidFunctions"                -> "Invalid setting for ProcessingFunctions: `1`; using defaults instead.",
    "InvalidHandlerArguments"         -> "Invalid value for $ChatHandlerData: `1`; resetting to default value.",
    "InvalidHandlerKeys"              -> "Invalid setting for HandlerFunctionsKeys: `1`; using defaults instead.",
    "InvalidHandlers"                 -> "Invalid setting for HandlerFunctions: `1`; using defaults instead.",
    "InvalidMessages"                 -> "The value `2` returned by `1` is not a valid list of messages.",
    "InvalidOptionValue"              -> "Invalid value for `1` option: `2`.",
    "InvalidPromptGeneratorPosition"  -> "Invalid position spec for prompt generator messages: `1`.",
    "InvalidPromptGeneratorRole"      -> "Invalid role for prompt generator messages: `1`. Valid values are: \"System\", \"Assistant\", or \"User\".",
    "InvalidRequestMethod"            -> "Invalid setting for RequestMethod: `1`; using \"ChatCompletions\" instead.",
    "InvalidResourceSpecification"    -> "The argument `1` is not a valid resource specification.",
    "InvalidResourceURL"              -> "The specified URL does not represent a valid resource object.",
    "InvalidRootSettings"             -> "The value `1` is not valid for root chat settings.",
    "InvalidSettingsKey"              -> "The value `1` is not a valid key for `2`.",
    "InvalidStreamingOutputMethod"    -> "Invalid streaming output method: `1`.",
    "InvalidWriteMethod"              -> "Invalid setting for NotebookWriteMethod: `1`; using default instead.",
    "ModelToolSupport"                -> "The model `1` does not support tools.",
    "NoAPIKey"                        -> "No API key defined.",
    "NotImplemented"                  -> "Action \"`1`\" is not implemented.",
    "NotInstallableResourceType"      -> "Resource type `1` is not an installable resource type for chat notebooks. Valid types are `2`.",
    "PersonaDirectoryNotFound"        -> "The directory `2` for persona `1` was not found.",
    "PersonaNotFound"                 -> "Persona `1` not found.",
    "RateLimitReached"                -> "Rate limit reached for requests. Please try again later.",
    "ResourceNotFound"                -> "Resource `1` not found.",
    "ResourceNotInstalled"            -> "The resource `1` is not installed.",
    "ResponsesAPIUnavailable"         -> "The \"Responses\" request method requires newer versions of the Wolfram/LLMFunctions and LLMConnections paclets.",
    "ServerMessageHeader"             -> "The server responded with the following message: \n\n",
    "ServerResponseEmpty"             -> "No content was received from server.",
    "ShowEditsFailed"                 -> "The changes to \"`1`\" could not be shown: `2`",
    "ToolNotFound"                    -> "Tool `1` not found.",
    "UnknownResponse"                 -> "Unexpected response from server",
    "UnknownStatusCode"               -> "Unexpected response from server with status code `StatusCode`",
    "URIUnavailable"                  -> "The URI `1` is from a previous kernel session and no longer available."
|> ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Current State Values*)
$ChatNotebookEvaluation = False;
$AutomaticAssistance    = False;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
$debug           = True;
$failed          = False;
$inDef           = False;
$internalFailure = None;
$messageSymbol   = Chatbook;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*optimizeEnclosures*)
optimizeEnclosures // ClearAll;
optimizeEnclosures // Attributes = { HoldFirst };
optimizeEnclosures[ s_Symbol ] := DownValues[ s ] = expandThrowInternalFailures @ optimizeEnclosures0 @ DownValues @ s;

optimizeEnclosures0 // ClearAll;
optimizeEnclosures0[ expr_ ] :=
    ReplaceAll[
        expr,
        HoldPattern[ e: Enclose[ _ ] | Enclose[ _, _ ] ] :>
            With[ { new = addEnclosureTags[ e, $ConditionHold ] },
                RuleCondition[ new, True ]
            ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandThrowInternalFailures*)
expandThrowInternalFailures // beginDefinition;

expandThrowInternalFailures[ expr_ ] :=
    ReplaceAll[
        expr,
        HoldPattern[ Verbatim[ HoldPattern ][ lhs_ ] :> rhs_ ] /;
            ! FreeQ[ HoldComplete @ rhs, HoldPattern @ Enclose[ _, throwInternalFailure, $enclosure ] ] :>
                ReplaceAll[
                    HoldPattern[ e$: lhs ] :> rhs,
                    HoldPattern @ Enclose[ eval_, throwInternalFailure, $enclosure ] :>
                        Module[ { eh = HoldComplete @ e$ }, Enclose[ eval, internalFailureFunction @ eh, $enclosure ] ]
                ]
    ];

expandThrowInternalFailures // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*internalFailureFunction*)
internalFailureFunction // ClearAll;
internalFailureFunction // Attributes = { HoldAllComplete };
internalFailureFunction[ held_ ][ args___ ] := Replace[ held, HoldComplete[ e_ ] :> throwInternalFailure[ e, args ] ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addEnclosureTags*)
addEnclosureTags // ClearAll;
addEnclosureTags // Attributes = { HoldFirst };

addEnclosureTags[ Enclose[ expr_ ], wrapper_ ] :=
    addEnclosureTags[ Enclose[ expr, #1 & ], wrapper ];

addEnclosureTags[ Enclose[ expr_, func_ ], wrapper_ ] :=
    Module[ { held, replaced },
        held = HoldComplete @ expr;
        replaced = held /. $enclosureTagRules;
        Replace[ replaced, HoldComplete[ e_ ] :> wrapper @ Enclose[ e, func, $enclosure ] ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$enclosureTagRules*)
$enclosureTagRules // ClearAll;
(* :!CodeAnalysis::Disable::NoSurroundingEnclose:: *)
$enclosureTagRules := $enclosureTagRules = Dispatch @ {
    expr_Enclose                                      :> expr,

    HoldPattern @ Confirm[ expr_ ]                    :> Confirm[ expr, Null, $enclosure ],
    HoldPattern @ Confirm[ expr_, info_ ]             :> Confirm[ expr, info, $enclosure ],

    HoldPattern @ ConfirmBy[ expr_, f_ ]              :> ConfirmBy[ expr, f, Null, $enclosure ],
    HoldPattern @ ConfirmBy[ expr_, f_, info_ ]       :> ConfirmBy[ expr, f, info, $enclosure ],

    HoldPattern @ ConfirmMatch[ expr_, patt_ ]        :> ConfirmMatch[ expr, patt, Null, $enclosure ],
    HoldPattern @ ConfirmMatch[ expr_, patt_, info_ ] :> ConfirmMatch[ expr, patt, info, $enclosure ],

    HoldPattern @ ConfirmQuiet[ expr_ ]               :> ConfirmQuiet[ expr, All, Null, $enclosure ],
    HoldPattern @ ConfirmQuiet[ expr_, patt_ ]        :> ConfirmQuiet[ expr, patt, Null, $enclosure ],
    HoldPattern @ ConfirmQuiet[ expr_, patt_, info_ ] :> ConfirmQuiet[ expr, patt, info, $enclosure ],

    HoldPattern @ ConfirmAssert[ expr_ ]              :> ConfirmAssert[ expr, Null, $enclosure ],
    HoldPattern @ ConfirmAssert[ expr_, info_ ]       :> ConfirmAssert[ expr, info, $enclosure ]
};

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*beginDefinition*)
beginDefinition // ClearAll;
beginDefinition // Attributes = { HoldFirst };
beginDefinition::Unfinished =
"Starting definition for `1` without ending the current one.";

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
beginDefinition[ s_Symbol ] /; $debug && $inDef :=
    WithCleanup[
        $inDef = False
        ,
        Print @ TemplateApply[ beginDefinition::Unfinished, HoldForm @ s ];
        beginDefinition @ s
        ,
        $inDef = True
    ];
(* :!CodeAnalysis::EndBlock:: *)

beginDefinition[ s_Symbol ] := WithCleanup[ Unprotect @ s; ClearAll @ s, $inDef = True ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendFallthroughError*)
appendFallthroughError // ClearAll;
appendFallthroughError // Attributes = { HoldFirst };

appendFallthroughError[ s_Symbol, values: DownValues|UpValues ] :=
    Module[ { block = Internal`InheritedBlock, before, after },
        block[ { s },
            before = values @ s;
            appendFallthroughError0[ s, values ];
            after = values @ s;
        ];

        If[ TrueQ[ Length @ after > Length @ before ],
            values[ s ] = after,
            values[ s ]
        ]
    ];

appendFallthroughError0 // ClearAll;

appendFallthroughError0[ s_Symbol, OwnValues ] :=
    e: HoldPattern @ s :=
        throwInternalFailure[ e, "UnhandledOwnValues", HoldForm @ s ];

appendFallthroughError0[ s_Symbol, DownValues ] :=
    e: HoldPattern @ s[ ___ ] :=
        throwInternalFailure[ e, "UnhandledDownValues", HoldForm @ s ];

appendFallthroughError0[ s_Symbol, UpValues ] :=
    e: HoldPattern @ s[ ___ ][ ___ ] :=
        throwInternalFailure[ e, "UnhandledUpValues", HoldForm @ s ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendExportedFallthroughError*)
appendExportedFallthroughError // ClearAll;
appendExportedFallthroughError // Attributes = { HoldFirst };

appendExportedFallthroughError[ s_Symbol ] :=
    Module[ { block = Internal`InheritedBlock, before, after },
        block[ { s },
            before = DownValues @ s;
            appendExportedFallthroughError0 @ s;
            after = DownValues @ s;
        ];

        If[ TrueQ[ Length @ after > Length @ before ],
            DownValues[ s ] = after,
            DownValues[ s ]
        ]
    ];

appendExportedFallthroughError0 // ClearAll;
appendExportedFallthroughError0[ f_Symbol ] := f[ a___ ] :=
    catchTop[ throwFailure[ "InvalidArguments", f, HoldForm @ f @ a ], f ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*endDefinition*)
endDefinition // beginDefinition;
endDefinition // Attributes = { HoldFirst };

endDefinition[ s_Symbol ] := endDefinition[ s, DownValues ];

endDefinition[ s_Symbol, None ] := $inDef = False;

endDefinition[ s_Symbol, values: DownValues|UpValues ] :=
    WithCleanup[
        optimizeEnclosures @ s;
        appendFallthroughError[ s, values ],
        $inDef = False
    ];

endDefinition[ s_Symbol, list_List ] := (endDefinition[ s, #1 ] &) /@ list;

endDefinition // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*endExportedDefinition*)
endExportedDefinition // beginDefinition;
endExportedDefinition // Attributes = { HoldFirst };

endExportedDefinition[ s_Symbol ] :=
    WithCleanup[
        optimizeEnclosures @ s;
        appendExportedFallthroughError @ s,
        $inDef = False
    ];

endExportedDefinition // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Resource Functions*)
importResourceFunction // beginDefinition;
importResourceFunction::failure = "[ERROR] Failed to import resource function `1`. Aborting MX build.";
importResourceFunction // Attributes = { HoldFirst };

importResourceFunction[ name_String ] :=
    importResourceFunction[ None, name ];

importResourceFunction[ symbol_Symbol, name_String ] :=
    importResourceFunction[ symbol, name, Lookup[ $resourceVersions, name ] ];

importResourceFunction[ symbol_Symbol, name_String, version_ ] /; $mxFlag := Enclose[
    Block[ { PrintTemporary },
        Module[ { sourceContext, targetContext, definition, replaced, inlined, newSymbol },

            ConfirmAssert @ StringQ @ version;
            sourceContext = ConfirmBy[ ResourceFunction[ name, "Context", ResourceVersion -> version ], StringQ ];
            targetContext = $resourceFunctionContext<>name<>"`";
            definition    = ConfirmMatch[ ResourceFunction[ name, "DefinitionList" ], _Language`DefinitionList ];

            replaced = ConfirmMatch[
                ResourceFunction[ "ReplaceContext", ResourceVersion -> $resourceVersions[ "ReplaceContext" ] ][
                    definition,
                    sourceContext -> targetContext
                ],
                _Language`DefinitionList
            ];

            inlined = ConfirmMatch[ inlineDependentResourceFunctions @ replaced, _Language`DefinitionList ];

            $importedResourceFunctions[ name ] = version;
            KeyDropFrom[ $dependentResourceFunctions, Keys @ $importedResourceFunctions ];

            ConfirmMatch[ Language`ExtendedFullDefinition[ ] = inlined, _Language`DefinitionList ];

            newSymbol = ConfirmMatch[ Symbol[ targetContext<>name ], _Symbol? AtomQ ];

            importResourceFunction[ symbol, name, version ] =
                If[ Unevaluated @ symbol === None,
                    newSymbol,
                    ConfirmMatch[ symbol = newSymbol, newSymbol ]
                ]
        ]
    ],
    (Message[ importResourceFunction::failure, name ]; Abort[ ]) &
];

importResourceFunction[ symbol: Except[ None, _Symbol ], name_String, version_String ] :=
    symbol := symbol = Block[ { PrintTemporary }, ResourceFunction[ name, "Function", ResourceVersion -> version ] ];

importResourceFunction // endDefinition;

$importedResourceFunctions = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*importDependentResourceFunctions*)
importDependentResourceFunctions // beginDefinition;

importDependentResourceFunctions[ ] :=
    importDependentResourceFunctions @ Keys @ $dependentResourceFunctions;

importDependentResourceFunctions[ { } ] :=
    Null;

importDependentResourceFunctions[ names: { __String } ] := (
    importResourceFunction /@ names;
    KeyDropFrom[ $dependentResourceFunctions, names ];
    importDependentResourceFunctions @ Keys @ $dependentResourceFunctions
);

importDependentResourceFunctions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*inlineDependentResourceFunctions*)
inlineDependentResourceFunctions // beginDefinition;

inlineDependentResourceFunctions[ definition_ ] := ReplaceAll[
    definition,
    {
        HoldPattern @ ResourceFunction[ name_String, OptionsPattern[ ] ] :> RuleCondition[
            $dependentResourceFunctions[ name ] = True;
            Symbol[ $resourceFunctionContext<>name<>"`"<>name ]
        ],
        HoldPattern @ ResourceFunction[ name_String, "Function", OptionsPattern[ ] ] :> RuleCondition[
            $dependentResourceFunctions[ name ] = True;
            Symbol[ $resourceFunctionContext<>name<>"`"<>name ]
        ]
    }
];

inlineDependentResourceFunctions // endDefinition;


$dependentResourceFunctions = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Error Handling*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*catchTopAs*)
catchTopAs // beginDefinition;
catchTopAs[ sym_Symbol ] := Function[ eval, catchTop[ eval, sym ], { HoldAllComplete } ];
catchTopAs // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*catchTop*)
catchTop // beginDefinition;
catchTop // Attributes = { HoldFirst };

catchTop[ eval_ ] := catchTop[ eval, Chatbook ];

catchTop[ eval_, sym_Symbol ] :=
    Block[
        {
            $chatEvaluationID    = createUUID[ ],
            $currentChatSettings = None,
            $messageSymbol       = Replace[ $messageSymbol, Chatbook -> sym ],
            $catching            = True,
            $failed              = False,
            catchTop             = # &,
            catchTopAs           = (#1 &) &
        },
        $chatStartTime = AbsoluteTime[ ];
        Catch[ setServiceCallerAndID[ eval, $chatEvaluationID ], $catchTopTag ]
    ];

catchTop // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*catchAlways*)
catchAlways // beginDefinition;
catchAlways // Attributes = { HoldFirst };
catchAlways[ eval_ ] := catchAlways[ eval, Chatbook ];
catchAlways[ eval_, sym_Symbol ] := Catch[ catchTop[ eval, sym ], $catchTopTag ];
catchAlways // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*catchQuiet*)
(* Like Quiet @ catchAlways @ eval, but a failure that is caught here does not count as a failure of the enclosing
   catchTop. Otherwise, the messages of any later failures in that catchTop would be silenced too. *)
catchQuiet // beginDefinition;
catchQuiet // Attributes = { HoldFirst };
catchQuiet[ eval_ ] := Block[ { $failed = TrueQ @ $failed }, Quiet @ catchAlways @ eval ];
catchQuiet // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*catchHandled*)
(* Like Catch[ eval, $catchTopTag, handler ], for a handler that handles failures (e.g. by returning something else) whose
   messages have been shown. Such a failure does not count as a failure of the enclosing catchTop, so it doesn't silence
   the messages of later failures in that catchTop. What the handler throws again goes to the enclosing catchTop. *)
catchHandled // beginDefinition;
catchHandled // Attributes = { HoldFirst };
catchHandled[ eval_, handler_ ] := Block[ { $failed = TrueQ @ $failed }, Catch[ eval, $catchTopTag, handler ] ];
catchHandled // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*catchMine*)
catchMine // beginDefinition;
catchMine // Attributes = { HoldFirst };
catchMine /: HoldPattern[ f_Symbol[ args___ ] := catchMine[ rhs_ ] ] := f[ args ] := catchTop[ rhs, f ];
catchMine[ eval_ ] := catchTop @ eval;
catchMine // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*throwTop*)
throwTop // beginDefinition;
throwTop[ expr_ ] := If[ TrueQ @ $catching, Throw[ Unevaluated @ expr, $catchTopTag ], expr ];
throwTop // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*throwMessageDialog*)
throwMessageDialog // beginDefinition;

throwMessageDialog[ t_String, args___ ] /; StringQ @ MessageName[ Chatbook, t ] :=
    With[ { s = $messageSymbol },
        blockProtected[ { s }, MessageName[ s, t ] = MessageName[ Chatbook, t ] ];
        throwMessageDialog @ TemplateApply[
            MessageName[ s, t ],
            Replace[ { args }, { as_Association } :> as ],
            InsertionFunction -> Function @ ToString[ Short @ #, PageWidth -> 60 ]
        ]
    ];

throwMessageDialog[ message_ ] :=
    throwTop @ DefinitionNotebookClient`FancyMessageDialog[ "Chatbook", message ];

throwMessageDialog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*throwFailure*)
throwFailure // beginDefinition;
throwFailure // Attributes = { HoldFirst };

throwFailure[ msg_, args___ ] :=
    With[ { failure = messageFailure[ msg, args ] },
        If[ TrueQ @ $catching,
            Throw[ failure, $catchTopTag ],
            failure
        ]
    ];

throwFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*messageFailure*)
messageFailure // Attributes = { HoldFirst };

messageFailure[ "Internal"|Chatbook::Internal, args___ ] := (
    General::ChatbookInternal = Chatbook::Internal;
    messageFailure[ General::ChatbookInternal, args ]
);

messageFailure[ t_String, args___ ] :=
    With[ { s = $messageSymbol },
        If[ StringQ @ MessageName[ s, t ],
            messageFailure[ MessageName[ s, t ], args ],
            If[ StringQ @ MessageName[ Chatbook, t ],
                blockProtected[ { s }, MessageName[ s, t ] = MessageName[ Chatbook, t ] ];
                messageFailure[ MessageName[ s, t ], args ],
                throwInternalFailure @ messageFailure[ t, args ]
            ]
        ]
    ];

messageFailure[ args___ ] :=
    Module[ { quiet, message },
        quiet   = If[ TrueQ @ $failed, Quiet, Identity ];
        message = messageFailure0;
        WithCleanup[
            StackInhibit @ promoteSourceInfo @ convertCloudFailure @ quiet @ message @ args,
            If[ TrueQ @ $catching, $failed = True ]
        ]
    ];

(* https://resources.wolframcloud.com/FunctionRepository/resources/MessageFailure *)
importResourceFunction[ messageFailure0, "MessageFailure" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*convertCloudFailure*)
convertCloudFailure // beginDefinition;

convertCloudFailure[ Failure[
    "Chatbook::Internal",
    as: KeyValuePattern @ { "MessageParameters" :> { Hyperlink[ _, url_ ], params___ } }
] ] /; $CloudEvaluation :=
    Failure[
        "Chatbook::Internal",
        Association[
            as,
            "MessageParameters" -> { "", params },
            "Link"              -> Hyperlink[ "Report this issue \[RightGuillemet]", url ]
        ]
    ];

convertCloudFailure[ failure_ ] :=
    failure;

convertCloudFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*promoteSourceInfo*)
promoteSourceInfo // beginDefinition;

promoteSourceInfo[ Failure[
    "Chatbook::Internal",
    as: KeyValuePattern[ "MessageParameters" :> { _, KeyValuePattern[ "Information" -> info_String ] } ]
] ] := Failure[ "Chatbook::Internal", <| as, "Source" -> info |> ];

promoteSourceInfo[ failure_ ] := failure;

promoteSourceInfo // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*messagePrint*)
messagePrint // Attributes = { HoldFirst };
messagePrint[ args___ ] := WithCleanup[ $failed = False, messageFailure @ args, $failed = False ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*blockProtected*)
blockProtected // beginDefinition;
blockProtected // Attributes = { HoldAll };
blockProtected[ { s___Symbol }, eval_ ] := Module[ { p }, WithCleanup[ p = Unprotect @ s, eval, Protect @@ p ] ];
blockProtected[ s_Symbol, eval_ ] := blockProtected[ { s }, eval ];
blockProtected // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*throwInternalFailure*)
throwInternalFailure // beginDefinition;
throwInternalFailure // Attributes = { HoldFirst };

throwInternalFailure[ HoldForm[ eval_ ], a___ ] := throwInternalFailure[ eval, a ];

throwInternalFailure[ eval_, a___ ] :=
    Block[ { $internalFailure = $lastInternalFailure = makeInternalFailureData[ eval, a ] },
        throwFailure[ Chatbook::Internal, $bugReportLink, $internalFailure ]
    ];

throwInternalFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInternalFailureData*)
makeInternalFailureData // Attributes = { HoldFirst };

makeInternalFailureData[ eval_, Failure[ tag_, as_Association ], args___ ] :=
    StackInhibit @ Module[ { $stack = Stack[ _ ] },
        maskOpenAIKey @ DeleteMissing @ <|
            "Evaluation"  :> eval,
            KeyTake[ as, $priorityFailureKeys ],
            "Stack"       :> $stack,
            "Failure"     -> Failure[ tag, Association[ KeyDrop[ as, $priorityFailureKeys ], as ] ],
            "Arguments"   -> { args }
        |>
    ];

makeInternalFailureData[ eval_, args___ ] :=
    StackInhibit @ Module[ { $stack = Stack[ _ ] },
        maskOpenAIKey @ <|
            "Evaluation" :> eval,
            "Stack"      :> $stack,
            "Arguments"  -> { args }
        |>
    ];

$priorityFailureKeys = { "Information", "ConfirmationType", "Expression", "Function", "Pattern", "Test" };

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*needsPackage*)
(* Loads a package if it isn't loaded yet. If an abort (e.g. Alt+.) interrupted that, the context would already be in
   $Packages but definitions would be missing, and Needs wouldn't load it again for the rest of the session. So aborts
   are deferred until it has finished loading. Needs can also check for a paclet update first, which can take long.
   FindFile does the same check, so it's called before, where it can still be aborted: *)
needsPackage // beginDefinition;

needsPackage[ context_String ] :=
    If[ ! MemberQ[ $Packages, context ],
        FindFile @ context;
        AbortProtect @ Needs[ context -> None ]
    ];

needsPackage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*setServiceCallerAndID*)
setServiceCallerAndID // beginDefinition;
setServiceCallerAndID // Attributes = { HoldFirst };

setServiceCallerAndID[ eval_, uuid_String ] := (
    Quiet @ needsPackage[ "ServiceFramework`" ];
    Block[ { ServiceFramework`$TransactionID = uuid }, setServiceCaller @ eval ]
);

setServiceCallerAndID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*setServiceCaller*)
setServiceCaller // beginDefinition;

setServiceCaller[ eval_ ] :=
    setServiceCaller[ eval, chatbookServiceCaller[ ] ];

setServiceCaller[ eval_, caller_ ] := (
    Quiet @ needsPackage[ "ServiceFramework`" ];
    setServiceCaller[ eval, caller, ServiceFramework`$Caller ]
);

setServiceCaller[ eval_, caller: $$serviceCaller, { current___ } ] :=
    Block[ { ServiceFramework`$Caller = DeleteDuplicates @ Flatten @ { current, $chatbookCaller, caller } },
        eval
    ];

setServiceCaller[ eval_, caller_, _ ] :=
    setServiceCaller[ eval, caller, { } ];

setServiceCaller // Attributes = { HoldFirst };
setServiceCaller // endDefinition;


$chatbookCaller := $chatbookCaller = "Chatbook-" <> $thisPaclet[ "Version" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatbookServiceCaller*)
chatbookServiceCaller // beginDefinition;

chatbookServiceCaller[ ] := Flatten @ {
    If[ TrueQ @ $WorkspaceChat, "WorkspaceChat", Nothing ],
    If[ TrueQ @ $SidebarChat, "SidebarChat", Nothing ],
    Replace[ $serviceCaller, Except[ $$serviceCaller ] -> Nothing ]
};

chatbookServiceCaller // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Bug Report Link Generation*)

$issuesURL = "https://github.com/WolframResearch/Chatbook/issues/new";

$maxBugReportURLSize = 7000;
(*
    RFC 7230 recommends clients support 8000: https://www.rfc-editor.org/rfc/rfc7230#section-3.1.1
    Long bug report links might not work in old versions of IE,
    but using IE these days should probably be considered user error.
*)

$maxPartLength = 500;

$thisPaclet   := PacletObject[ "Wolfram/Chatbook" ];
$debugData    := debugData @ $thisPaclet[ "PacletInfo" ];
$settingsData := maskOpenAIKey @ $settings;
$releaseID    := $releaseID = getReleaseID @ $thisPaclet;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getReleaseID*)
getReleaseID[ paclet_PacletObject ] :=
    getReleaseID[ paclet, paclet[ "ReleaseID" ] ];

getReleaseID[ paclet_PacletObject, "$RELEASE_ID$" | "None" | Except[ _String ] ] :=
    getReleaseID0 @ paclet[ "Location" ];

getReleaseID[ paclet_, id_String ] := id;


getReleaseID0[ dir_? DirectoryQ ] :=
    Module[ { stdOut, id },
        stdOut = Quiet @ RunProcess[ { "git", "rev-parse", "HEAD" }, "StandardOutput", ProcessDirectory -> dir ];
        id = If[ StringQ @ stdOut, StringTrim @ stdOut, "" ];
        If[ StringMatchQ[ id, Repeated[ HexadecimalCharacter, { 40 } ] ],
            id,
            "None"
        ]
    ];

getReleaseID0[ ___ ] := "None";

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*debugData*)
debugData // beginDefinition;

debugData[ as_Association? AssociationQ ] := <|
    KeyTake[ as, { "Name", "Version" } ],
    "ReleaseID"             -> $releaseID,
    "EvaluationEnvironment" -> $EvaluationEnvironment,
    "FrontEndVersion"       -> $frontEndVersion,
    "KernelVersion"         -> SystemInformation[ "Kernel", "Version" ],
    "SystemID"              -> $SystemID,
    "Notebooks"             -> $Notebooks,
    "DynamicEvaluation"     -> $DynamicEvaluation,
    "SynchronousEvaluation" -> $SynchronousEvaluation,
    "TaskEvaluation"        -> MatchQ[ $CurrentTask, _TaskObject ]
|>;

debugData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$bugReportLink*)
$bugReportLink := Hyperlink[
    "Report this issue \[RightGuillemet]",
    trimURL @ URLBuild[ $issuesURL, { "title" -> "Insert Title Here", "labels" -> "bug", "body" -> bugReportBody[ ] } ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*bugReportBody*)
bugReportBody[ ] := bugReportBody @ $thisPaclet[ "PacletInfo" ];

bugReportBody[ as_Association? AssociationQ ] :=
    Module[ { debugData, stack, settings, internalFailure, bugReportText, file, data },

        debugData        = $debugData;
        stack            = $bugReportStack;
        settings         = $settings;
        internalFailure  = $internalFailure;

        bugReportText = TemplateApply[
            $bugReportBodyTemplate,
            TemplateVerbatim /@ <|
                "DebugData"       -> associationMarkdown @ debugData,
                "Stack"           -> stack,
                "Settings"        -> associationMarkdown @ takeRelevantSettings @ settings,
                "InternalFailure" -> markdownCodeBlock @ internalFailure,
                "SourceLink"      -> sourceLink @ internalFailure
            |>
        ];

        data = <|
            "ReportText"      -> bugReportText,
            "PacletInfo"      -> as,
            "DebugData"       -> debugData,
            "Stack"           -> stack,
            "Settings"        -> settings,
            "InternalFailure" -> internalFailure
        |>;

        file = File @ Export[
            FileNameJoin @ { $UserBaseDirectory, "Logs", "Chatbook", "LastInternalFailureData.mx" },
            data,
            "MX"
        ];

        WithCleanup[
            Unprotect[ $LastChatbookFailure, $LastChatbookFailureText ]
            ,
            $LastChatbookFailure     = file;
            $LastChatbookFailureText = bugReportText;
            ,
            Protect[ $LastChatbookFailure, $LastChatbookFailureText ]
        ];

        bugReportText
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*takeRelevantSettings*)
takeRelevantSettings // beginDefinition;
takeRelevantSettings[ settings_Association ] := maskOpenAIKey @ KeyDrop[ settings, $droppedSettingsKeys ];
takeRelevantSettings // endDefinition;

(* Settings that we don't need in debug data: *)
$droppedSettingsKeys = {
    "ServiceDefaultModel",
    "CurrentPreferencesTab",
    "PersonaFavorites",
    "VisiblePersonas"
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sourceLink*)
sourceLink[ KeyValuePattern[ "Information" -> info_String ] ] := sourceLink @ info;
sourceLink[ info_String ] := sourceLink @ StringSplit[ info, "@@" ];
sourceLink[ { tag_String, source_String } ] := sourceLink @ { tag, StringSplit[ source, ":" ] };
sourceLink[ { tag_String, { file_String, pos_String } } ] := sourceLink @ { tag, file, StringSplit[ pos, "-" ] };

sourceLink[ { tag_String, file_String, { lc1_String, lc2_String } } ] :=
    sourceLink @ { tag, file, StringSplit[ lc1, "," ], StringSplit[ lc2, "," ] };

sourceLink[ { tag_String, file_String, { l1_String, c1_String }, { l2_String, c2_String } } ] :=
    Module[ { id },
        id = Replace[ $releaseID, { "$RELEASE_ID$" | "None" | Except[ _String ] -> "main" } ];
        "\n\nhttps://github.com/WolframResearch/Chatbook/blob/"<>id<>"/"<>file<>"#L"<>l1<>"-L"<>l2
    ];

sourceLink[ ___ ] := "";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$bugReportBodyTemplate*)
$bugReportBodyTemplate = StringTemplate[ "\
Describe the issue in detail here. Attach any relevant screenshots or files. \
The section below was automatically generated. \
Remove any information that you do not wish to include in the report.\
\
%%SourceLink%%

<details>
<summary>Debug Data</summary>

%%DebugData%%

## Settings

%%Settings%%

## Failure Data

%%InternalFailure%%

## Stack Data
```
%%Stack%%
```

</details>",
Delimiters -> "%%"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$frontEndVersion*)
$frontEndVersion :=
    If[ TrueQ @ $cloudNotebooks,
        StringJoin[ "Cloud: ", ToString @ $CloudVersion ],
        StringJoin[ "Desktop: ", ToString @ UsingFrontEnd @ SystemInformation[ "FrontEnd", "Version" ] ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$bugReportStack*)
$bugReportStack := StringRiffle[
    Reverse @ Replace[
        DeleteAdjacentDuplicates @ Cases[
            Stack[ _ ],
            (HoldForm|HoldCompleteForm)[ (s_Symbol) | (s_Symbol)[ ___ ] | (s_Symbol)[ ___ ][ ___ ] ] /;
                AtomQ @ Unevaluated @ s && StringStartsQ[ Context @ s, "Wolfram`Chatbook`" ] :>
                    SymbolName @ Unevaluated @ s
        ],
        { a___, "throwInternalFailure", ___ } :> { a, "throwInternalFailure" }
    ],
    "\n"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$settings*)
$settings := Quiet @ Module[ { settings, styleInfo, assoc },

    settings = FirstCase[
        Unevaluated @ {
            AbsoluteCurrentValue @ { TaggingRules, "ChatNotebookSettings" },
            CurrentValue @ { TaggingRules, "ChatNotebookSettings" }
        },
        e_ :> With[ { as = Association @ e }, as /; AssociationQ @ as && as =!= <| |> ],
        <| |>
    ];

    styleInfo = styleSheetInfo @ { "WorkspaceChatStyleSheetInformation", "ChatStyleSheetInformation" };

    assoc = Association @ Select[ Association /@ { settings, styleInfo }, AssociationQ ];
    If[ AssociationQ @ assoc, KeyDrop[ assoc, "OpenAIKey" ], settings ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*styleSheetInfo*)
styleSheetInfo[ name_String ] := Replace[
    CurrentValue @ { StyleDefinitions, name },
    {
        KeyValuePattern[ TaggingRules -> tags: KeyValuePattern @ { } ] :> Association @ tags,
        ___ :> <| |>
    }
];

styleSheetInfo[ names: { ___String } ] :=
    Association @ Select[ styleSheetInfo /@ names, AssociationQ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*trimURL*)
trimURL[ url_String ] := trimURL[ url, $maxBugReportURLSize ];

trimURL[ url_String, limit_Integer ] /; StringLength @ url <= limit := url;

trimURL[ url_String, limit_Integer ] :=
    Module[ { sp, bt, nl, before, after, base, take },
        sp     = ("+"|"%20")...;
        bt     = URLEncode[ "```" ];
        nl     = (URLEncode[ "\r\n" ] | URLEncode[ "\n" ])...;
        before = Longest[ "%23%23"~~sp~~"Failure"~~sp~~"Data"~~nl~~bt~~nl ];
        after  = Longest[ nl~~bt~~nl~~"%3C%2Fdetails%3E" ];
        base   = StringLength @ StringReplace[ url, a: before ~~ ___ ~~ b: after :> a <> "\n" <> b ];
        take   = UpTo @ Max[ limit - base, 80 ];

        With[ { t = take },
            StringReplace[
                StringReplace[ url, a: before ~~ b__ ~~ c: after :> a <> StringTake[ b, t ] <> "\n" <> c ],
                "%%0A" | ("%"~~HexadecimalCharacter~~"%0A") :> "%0A"
            ]
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*associationMarkdown*)
associationMarkdown[ data_Association? AssociationQ ] := StringJoin[
    "| Property | Value |\n| --- | --- |\n",
    StringRiffle[
        KeyValueMap[
            Function[
                { k, v },
                StringJoin @ StringJoin[
                    "| ",
                    ToString @ ToString[ Unevaluated @ k, CharacterEncoding -> "UTF-8" ],
                    " | ``",
                    escapePipes @ truncatePartString @ ToString[
                        Unevaluated @ v,
                        InputForm,
                        CharacterEncoding -> "UTF-8"
                    ],
                    "`` |"
                ],
                HoldAllComplete
            ],
            data
        ],
        "\n"
    ]
];

associationMarkdown[ rules___ ] := With[ { as = Association @ rules }, associationMarkdown @ as /; AssociationQ @ as ];
associationMarkdown[ other_   ] := markdownCodeBlock @ other;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*maskOpenAIKey*)
maskOpenAIKey[ expr_ ] :=
    With[ { mask = "**********" },
        ReplaceAll[
            expr /. HoldPattern[ k:"APIKey"|"OpenAIKey" -> Except[ mask, _String ] ] :> (k -> mask),
            a: (KeyValuePattern[ k:"APIKey"|"OpenAIKey" -> Except[ mask, _String ] ])? AssociationQ :>
                RuleCondition @ Insert[ a, k -> mask, Key[ k ] ]
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*markdownCodeBlock*)
markdownCodeBlock[ as_Association? AssociationQ ] :=
    "```\n<|\n" <> StringRiffle[ ruleToString /@ Normal[ as, Association ], ",\n" ] <> "\n|>\n```\n";

markdownCodeBlock[ expr_ ] := StringJoin[
    "```\n",
    StringTake[ ToString[ expr, InputForm, PageWidth -> $maxPartLength ], UpTo @ $maxBugReportURLSize ],
    "\n```\n"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*ruleToString*)
ruleToString[ a_ -> b_ ] := StringJoin[
    "  ",
    ToString[ Unevaluated @ a, InputForm ],
    " -> ",
    truncatePartString @ ToString[ Unevaluated @ b, InputForm ]
];

ruleToString[ a_ :> b_ ] := StringJoin[
    "  ",
    ToString[ Unevaluated @ a, InputForm ],
    " :> ",
    truncatePartString @ ToString[ Unevaluated @ b, InputForm ]
];

ruleToString[ other_ ] := truncatePartString @ ToString[ Unevaluated @ other, InputForm ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*truncatePartString*)
truncatePartString[ string_ ] := truncatePartString[ string, $maxPartLength ];

truncatePartString[ string_String, max_Integer ] :=
    If[ StringLength @ string > max, StringTake[ string, UpTo @ max ] <> "...", string ];

truncatePartString[ other_, max_Integer ] := truncatePartString[ ToString[ Unevaluated @ other, InputForm ], max ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*escapePipes*)
escapePipes[ string_String ] := StringReplace[ string, "|" -> "\\|" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Assets*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatbookIcon*)
(*
    Gets an icon by name from the "ChatbookExpressions" front end resource.
    Any arguments after `False` are passed to function resources.
*)
chatbookIcon // beginDefinition;
chatbookIcon[ name_String ] := chatbookIcon[ name, False ];
chatbookIcon[ name_String, False ] := Dynamic @ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", name ];
chatbookIcon[ name_String, False, args__ ] := Dynamic @ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", name ][ args ]; (* Function resources *)
chatbookIcon[ name_String, False, args__ ] /; $CloudEvaluation := RawBoxes @ FrontEndResource[ "ChatbookExpressions", name ][ args ]; (* CLOUD-25597 *)
chatbookIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*InlineTemplateBoxes*)
InlineTemplateBoxes // beginDefinition;
InlineTemplateBoxes[ expr_ ] := catchMine @ inlineTemplateBoxes @ expr;
InlineTemplateBoxes // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*inlineTemplateBox*)
inlineTemplateBox // beginDefinition;

inlineTemplateBox[ box: TemplateBox[ args_, name_String ] ] :=
    With[ { func = $templateBoxDisplayFunctions @ name },
        (
            inlineTemplateBox[ Verbatim[ box ] ] =
                inlineTemplateBoxes @ TemplateBox[ args, name, DisplayFunction -> func ]
        ) /; MatchQ[ func, _Function ]
    ];

inlineTemplateBox[ RawBoxes[ box_TemplateBox ] ] :=
    RawBoxes @ inlineTemplateBox @ box;

inlineTemplateBox[ expr_ ] := expr;

inlineTemplateBox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*inlineTemplateBoxes*)
inlineTemplateBoxes // beginDefinition;

inlineTemplateBoxes[ expr_ ] :=
    ReplaceRepeated[
        expr,
        TemplateBox[ args_, name_String ] :>
            With[ { func = $templateBoxDisplayFunctions @ name },
                TemplateBox[ args, name, DisplayFunction -> func ] /; MatchQ[ func, _Function ]
            ]
    ];

inlineTemplateBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$templateBoxDisplayFunctions*)
$templateBoxDisplayFunctions := Enclose[
    Module[ { file, functions },
        file = ConfirmBy[ $thisPaclet[ "AssetLocation", "DisplayFunctions" ], FileExistsQ, "File" ];
        functions = ConfirmBy[ Developer`ReadWXFFile @ file, AssociationQ, "Functions" ];
        If[ TrueQ @ $mxFlag, functions, $templateBoxDisplayFunctions = functions ]
    ],
    throwInternalFailure[ $templateBoxDisplayFunctions, ## ] &
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*templateBox*)
templateBox // beginDefinition;

templateBox[ args_List, name_String ] :=
    TemplateBox[ args, name ];

templateBox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Text and Expression Resources*)

(* FIXME: These need to go after beginDefinition and endDefinition initializations *)
(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*tr*)
(* Look up translations for `name` in text resources data files. *)
tr // beginDefinition;
tr[ name_? StringQ ] /; $CloudEvaluation := cloudTextResource @ name;
tr[ name_? StringQ ] := Dynamic @ FEPrivate`FrontEndResource[ "ChatbookStrings", name ];
tr // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*trRaw*)
trRaw // beginDefinition;
trRaw[ name_? StringQ ] /; $CloudEvaluation := cloudTextResource @ name;
trRaw[ name_? StringQ ] := chatbookString @ name;
trRaw // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatbookString*)
chatbookString // beginDefinition;

chatbookString[ name_String ] := Enclose[
    Catch @ Module[ { string },
        string = ConfirmMatch[ usingFrontEnd @ FrontEndResource[ "ChatbookStrings", name ], _String|$Failed, "String" ];
        If[ StringQ @ string, Throw @ string ];
        pacletDataRebuild[ ];
        ConfirmBy[ usingFrontEnd @ FrontEndResource[ "ChatbookStrings", name ], StringQ, "Retry" ]
    ],
    throwInternalFailure
];

chatbookString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*pacletDataRebuild*)
(* Gives True if it rebuilt the paclet data. PacletDataRebuild only keeps the startup data of installed paclets that are
   the newest copy, so it's skipped while a directory is loaded with PacletDirectoryLoad (e.g. in tests): it would remove
   the startup data of installed copies with a newer or equal copy in that directory, and new kernels would no longer
   load them (#2025). *)
pacletDataRebuild // beginDefinition;
pacletDataRebuild[ ] := pacletDataRebuild[ ] = If[ PacletDirectoryLoad[ ] === { }, PacletDataRebuild[ ]; True, False ];
pacletDataRebuild // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*trTemplate*)
(* Fills in the slots of a templated text resource, such as "Page `1` of `2`" or "Thought for `time` seconds". Like `tr`,
   the result is a `Dynamic` that looks up the resource when it's displayed, so it's in the front end's current language.
   The front end can't fill in slots by itself, so this `Dynamic` is evaluated by the front end's "System" kernel, which
   is always running, so it needs neither the main kernel nor Chatbook (e.g. when a saved chat is opened). It only uses
   System functions and has no tracked symbols, so it's evaluated once when displayed.
   Slots are filled with positional arguments (`1`, `2`, ...) or with the values of an association (`name`). Values can
   be any expressions, including Dynamic expressions with DynamicModule variables. They're given to the front end as a
   list of rules, since DynamicModule doesn't localize variables inside an association. *)
trTemplate // beginDefinition;

trTemplate[ name_? StringQ, as_Association ] :=
    trTemplate0[ name, KeyValueMap[ ToString @ #1 -> #2 &, as ] ];

trTemplate[ name_? StringQ, args___ ] :=
    trTemplate0[ name, MapIndexed[ ToString @ First @ #2 -> #1 &, { args } ] ];

trTemplate // endDefinition;


trTemplate0 // beginDefinition;

(* The template is split at backticks, so the slot names are at the even positions. The label is saved in notebooks, so
   it only uses System symbols (the variables are in the Typeset context). Its arguments are the resource name,
   the slot rules and the template, so it can be matched by these (see Serialization.wl). If the front end doesn't have
   the resource (e.g. an older Chatbook opening a newer notebook), only the slot values are shown: *)
$trTemplateFunction = Function[
    { Typeset`name, Typeset`rules, Typeset`template },
    Style[
        If[ StringQ @ Typeset`template,
            Row @ MapIndexed[
                If[ EvenQ @ First @ #2, Replace[ #1, Append[ Typeset`rules, _ -> "" ] ], #1 ] &,
                StringSplit[ Typeset`template, "`", All ]
            ],
            Row[ Last /@ Typeset`rules, " " ]
        ],
        ShowStringCharacters -> False
    ]
];

trTemplate0[ name_String, rules_List ] /; $CloudEvaluation :=
    $trTemplateFunction[ name, rules, cloudTextResource @ name ];

trTemplate0[ name_String, rules_List ] := With[ { f = $trTemplateFunction },
    Dynamic[ f[ name, rules, FrontEndResource[ "ChatbookStrings", name ] ], Evaluator -> "System", TrackedSymbols :> { } ]
];

trTemplate0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*trPaclet*)
(* Looks up the English text for `name` in this paclet's own text resources without using a front end. trRaw launches a
   front end in a headless kernel, which is slow, and that front end resolves text resources from the installed Chatbook
   paclet, which might not be the one that is loaded: *)
trPaclet // beginDefinition;
trPaclet[ name_? StringQ ] := cloudTextResource @ name;
trPaclet // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$cloudTextResources*)
$cloudTextResources := getCloudTextResources[ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudTextResource*)
cloudTextResource // beginDefinition;
cloudTextResource[ name_String ] := cloudTextResource[ name, $cloudTextResources ];
cloudTextResource[ name_String, resources_Association ] := cloudTextResource[ name, resources[ name ] ];
cloudTextResource[ name_String, string_String ] := cloudTextResource[ name ] = string;
cloudTextResource // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCloudTextResources*)
getCloudTextResources // beginDefinition;

getCloudTextResources[ ] := Enclose[
    Module[ { file, string, assoc },

        file = ConfirmBy[
            FileNameJoin @ { $thisPaclet[ "Location" ], "FrontEnd", "TextResources", "ChatbookStrings.tr" },
            FileExistsQ,
            "File"
        ];

        string = ConfirmBy[ ReadString @ file, StringQ, "String" ];

        assoc = ConfirmBy[
            First[
                StringCases[
                    string,
                    "@@resource ChatbookStrings" ~~ WhitespaceCharacter... ~~ rules: Shortest[ "{" ~~ ___ ~~ "}" ] :>
                        Association @ ToExpression @ rules,
                    1
                ],
                $Failed
            ],
            AssociationQ,
            "Association"
        ];

        getCloudTextResources[ ] = assoc
    ],
    throwInternalFailure
];

getCloudTextResources // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatbookExpression*)
chatbookExpression // beginDefinition;
chatbookExpression[ name_String ] /; $CloudEvaluation := RawBoxes @ cloudChatbookExpression @ name;
chatbookExpression[ name_String ] := Dynamic @ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", name ];
chatbookExpression[ name_String, args__ ] /; $CloudEvaluation := RawBoxes @ cloudChatbookExpression[ name ][ args ];
chatbookExpression[ name_String, args__ ] := Dynamic @ RawBoxes[ FEPrivate`FrontEndResource[ "ChatbookExpressions", name ][ args ] ];
chatbookExpression // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$cloudChatbookExpressions*)
$cloudChatbookExpressions := getCloudChatbookExpressions[ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudChatbookExpression*)
cloudChatbookExpression // beginDefinition;
cloudChatbookExpression[ name_String ] := cloudChatbookExpression[ name, $cloudChatbookExpressions ];
cloudChatbookExpression[ name_String, resources_Association ] := cloudChatbookExpression[ name, resources[ name ] ];
cloudChatbookExpression[ name_String, expr_ ] := cloudChatbookExpression[ name ] = expr;
cloudChatbookExpression // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCloudChatbookExpressions*)
getCloudChatbookExpressions // beginDefinition;

getCloudChatbookExpressions[ ] := Enclose[
    Module[ { file, string, assoc },

        file = ConfirmBy[
            FileNameJoin @ { $thisPaclet[ "Location" ], "FrontEnd", "TextResources", "ChatbookResources.tr" },
            FileExistsQ,
            "File"
        ];

        string = ConfirmBy[ ReadString @ file, StringQ, "String" ];

        assoc = ConfirmBy[
            First[
                StringCases[
                    string,
                    Shortest @ StringExpression[
                        "@@resource ChatbookExpressions",
                        WhitespaceCharacter...,
                        "{",
                        exprs__,
                        "}",
                        WhitespaceCharacter...,
                        "@|"
                    ] :> Association @ ToExpression[ "{" <> exprs <> "}" ],
                    1
                ],
                $Failed
            ],
            AssociationQ,
            "Association"
        ];

        getCloudChatbookExpressions[ ] = assoc
    ],
    throwInternalFailure
];

getCloudChatbookExpressions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudShrinkToFit*)
cloudShrinkToFit[ TemplateBox[ _, s_String, ___ ], size_ ] :=
    cloudShrinkToFit[ FrontEndResource[ "ChatbookExpressions", s ], size ]

cloudShrinkToFit[ Dynamic[ RawBoxes[ FEPrivate`FrontEndResource[ "ChatbookExpressions", s_String ] ] ], size_ ] := 
    cloudShrinkToFit[ FrontEndResource[ "ChatbookExpressions", s ], size ]

cloudShrinkToFit[ Dynamic[ RawBoxes[ FEPrivate`FrontEndResource[ "ChatbookExpressions", s_String ] ] ], size_ ] := 
    cloudShrinkToFit[ FrontEndResource[ "ChatbookExpressions", s ], size ]

cloudShrinkToFit[ DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", s_String ] ], size_ ] := 
    cloudShrinkToFit[ FrontEndResource[ "ChatbookExpressions", s ], size ]

cloudShrinkToFit[ FEPrivate`FrontEndResource[ "ChatbookExpressions", s_String ], size_ ] := 
    cloudShrinkToFit[ FrontEndResource[ "ChatbookExpressions", s ], size ]

cloudShrinkToFit[ Graphics[ a___, ImageSize -> _, b___ ], size_ ] := Graphics[ a, ImageSize -> size, b ]
cloudShrinkToFit[ Graphics[ a___ ], size_ ] := Graphics[ a, ImageSize -> size ]
cloudShrinkToFit[ GraphicsBox[ a___, ImageSize -> _, b___ ], size_ ] := RawBoxes @ GraphicsBox[ a, ImageSize -> size, b ]
cloudShrinkToFit[ GraphicsBox[ a___ ], size_ ] := RawBoxes @ GraphicsBox[ a, ImageSize -> size ]
cloudShrinkToFit[ other_, size_ ] := other

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Version Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sufficientVersionQ*)
sufficientVersionQ // beginDefinition;
sufficientVersionQ[ version_? NumberQ ] := TrueQ[ $VersionNumber >= version ];
sufficientVersionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*insufficientVersionQ*)
insufficientVersionQ // beginDefinition;
insufficientVersionQ[ version_? NumberQ ] := TrueQ[ $VersionNumber < version ];
insufficientVersionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*allowExternalLLMConnectivityQ*)
(* False if LLM requests made through ServiceExecute/LLMServices are blocked by System`$AllowExternalLLMConnectivity
   (available in 16.0+). This reads only the kernel symbol, so it can be used while building dynamic content without
   making it depend on front end options: *)
allowExternalLLMConnectivityQ // beginDefinition;
allowExternalLLMConnectivityQ[ ] := ! (sufficientVersionQ[ 16.0 ] && System`$AllowExternalLLMConnectivity === False);
allowExternalLLMConnectivityQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*allowInternetQ*)
(* False if $AllowInternet is False, which blocks every request that the service framework sends (giving messages such
   as ServiceSubmit::isrv), including requests to a local server such as Ollama. Only the kernel symbol is read, since
   it's what blocks the requests, and reading the front end's "AllowDownloads" option would be a front end call: *)
allowInternetQ // beginDefinition;
allowInternetQ[ ] := $AllowInternet =!= False;
allowInternetQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmRequestsAllowedQ*)
(* True unless LLM requests through the service framework would be blocked by either setting: *)
llmRequestsAllowedQ // beginDefinition;
llmRequestsAllowedQ[ ] := allowExternalLLMConnectivityQ[ ] && allowInternetQ[ ];
llmRequestsAllowedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmRequestsBlockedFailure*)
(* The failure for a chat that is not sent because llmRequestsAllowedQ[ ] is False. It's written to the chat output (in
   the front end's language) without also issuing a message, since the output already shows it. Its "Action" is the
   preferences page that has the setting, which clicking the message in the chat output opens (see errorCell): *)
llmRequestsBlockedFailure // beginDefinition;

llmRequestsBlockedFailure[ ] :=
    If[ allowExternalLLMConnectivityQ[ ],
        llmRequestsBlockedFailure[ "InternetDisabled", "ChatbarWolframDisabledInternet" ],
        llmRequestsBlockedFailure[ "ExternalLLMConnectivityDisabled", "PreferencesContentAIDisabled" ]
    ];

(* If the front end doesn't have the text resource (e.g. it's using the resources of an older Chatbook), the English
   text from this paclet is used instead of failing: *)
llmRequestsBlockedFailure[ tag_String, name_String ] :=
    Failure[
        tag,
        <|
            "MessageTemplate"   -> Replace[ Quiet @ catchAlways @ trRaw @ name, Except[ _String ] :> trPaclet @ name ],
            "MessageParameters" -> { },
            "Action"            -> tag
        |>
    ];

llmRequestsBlockedFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Session Caches*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*addToCache*)
addToCache // beginDefinition;
addToCache // Attributes = { HoldFirst };

(* Stores value for key in the association held by cache and gives value. Caches that live for the whole session must be
   bounded, so when a cache has size entries, its oldest half is discarded first (as for $tokenCountCache in
   ChatMessages.wl). Callers look the key up first, as in Lookup[ cache, key, addToCache[ cache, size, key, value ] ],
   so that the value is only computed when it is missing: *)
addToCache[ cache_Symbol, size_Integer, key_, value_ ] := (
    If[ Length @ cache >= size, cache = Take[ cache, -Floor[ size / 2 ] ] ];
    cache[ key ] = value
);

addToCache // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*MX Build Utilities*)
$mxInitializations := $mxInitializations = Internal`Bag[ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*addToMXInitialization*)
addToMXInitialization // beginDefinition;
addToMXInitialization // Attributes = { HoldAllComplete };
addToMXInitialization[ ] := Null;
addToMXInitialization[ Null ] := Null;
addToMXInitialization[ eval___ ] /; $mxFlag := Internal`StuffBag[ $mxInitializations, HoldComplete @ eval ];
addToMXInitialization[ ___ ] := Null;
addToMXInitialization // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*mxInitialize*)
mxInitialize // beginDefinition;
mxInitialize // Attributes = { HoldAllComplete };

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
mxInitialize[ eval___ ] /; $mxFlag :=
    Module[ { result },

        result = catchTop[
            addToMXInitialization @ eval;
            ReleaseHold @ Internal`BagPart[ $mxInitializations, All ]
        ];

        If[ FailureQ @ result,
            Print[ "[ERROR] MX initialization failed. Aborting MX build: ", result ];
            Abort[ ]
        ]
    ];
(* :!CodeAnalysis::EndBlock:: *)

mxInitialize[ eval___ ] := Null;

mxInitialize // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    $debug = False;
    $cloudChatbookExpressions;
    $cloudTextResources;
    $releaseID;
    importDependentResourceFunctions[ ];
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];