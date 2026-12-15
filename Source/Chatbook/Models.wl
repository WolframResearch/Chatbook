(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Models`" ];
Begin[ "`Private`" ];

(* :!CodeAnalysis::BeginBlock:: *)

Needs[ "Wolfram`Chatbook`"         ];
Needs[ "Wolfram`Chatbook`Actions`" ];
Needs[ "Wolfram`Chatbook`Common`"  ];
Needs[ "Wolfram`Chatbook`UI`"      ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
(* Add additional supported models here as needed. The first one that LLMKit lists as available is used.
   TODO: Add "gpt-6.2-sol" (or "gpt-6.1-sol") before "gpt-5.4" once it has been tested end to end with LLMKit. These
         need the responses endpoint ("ResponsesRequired" in $modelAutoSettings), and nothing tells Chatbook whether
         the server supports that endpoint, so the default would switch as soon as the server lists the model. *)
$llmKitPreferredModels = <|
    "Pro"      -> { "gpt-6.2-sol", "gpt-5.4" },
    "Research" -> { "gpt-6.2-sol", "gpt-5.4" },
    "Basic"    -> { "gpt-6.2-sol", "gpt-5.4" }
|>;

$$llmKitAccessLevel = Alternatives @@ Keys @ $llmKitPreferredModels;

$defaultLLMKitService   := Replace[ $llmKitService, Except[ _String ] :> "AzureOpenAI" ];
$defaultLLMKitModelName := defaultLLMKitModelName[ ];
$fallbackLLMKitModelName = "gpt-5.4-2026-03-05";

$$modelVersion = DigitCharacter.. ~~ (("." ~~ DigitCharacter...) | "");

$defaultModelIcon = "";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*LLMKit*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*defaultLLMKitModelName*)
defaultLLMKitModelName // beginDefinition;

defaultLLMKitModelName[ ] :=
    defaultLLMKitModelName @ getLLMKitInfo[ ];

defaultLLMKitModelName[ None ] :=
    $fallbackLLMKitModelName;

defaultLLMKitModelName[ as_Association ] :=
    defaultLLMKitModelName[ as[ "accessLevel" ], as[ "availableModels" ] ];

defaultLLMKitModelName[ level: $$llmKitAccessLevel, models_ ] := Enclose[
    ConfirmBy[ chooseFirstAvailableModel[ level, models ], StringQ, "ModelName" ],
    throwInternalFailure
];

defaultLLMKitModelName[ _, _ ] :=
    $fallbackLLMKitModelName;

defaultLLMKitModelName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseFirstAvailableModel*)
chooseFirstAvailableModel // beginDefinition;

chooseFirstAvailableModel[ level_String, models_ ] := Enclose[
    Module[ { preferred, available },
        preferred = ConfirmMatch[ Lookup[ $llmKitPreferredModels, level ], { __String }, "PreferredModels" ];
        available = ConfirmMatch[ extractModelNames @ models, { ___String }, "AvailableModels" ];
        (* If none of them can be used, choose the last one, which has been supported the longest: *)
        SelectFirst[ preferred, MemberQ[ available, #1 ] && usableLLMKitModelQ @ #1 &, Last @ preferred ]
    ],
    throwInternalFailure
];

chooseFirstAvailableModel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*usableLLMKitModelQ*)
(* Models that need the responses endpoint can't be the default if the installed paclets don't support it: *)
usableLLMKitModelQ // beginDefinition;

usableLLMKitModelQ[ name_String ] := Or[
    ! TrueQ @ autoModelSetting[ <| "Service" -> "OpenAI", "Name" -> name |>, "ResponsesRequired" ],
    TrueQ @ $responsesAPIAvailable
];

usableLLMKitModelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractModelNames*)
extractModelNames // beginDefinition;
extractModelNames[ _Missing ] := { };
extractModelNames[ models_List ] := Flatten[ extractModelNames /@ models ];
extractModelNames[ KeyValuePattern[ "ChatCompletion" -> models_List ] ] := extractModelNames @ models;
extractModelNames[ KeyValuePattern[ "ChatCompletion" -> models_Association ] ] := extractModelNames @ Values @ models;
extractModelNames[ KeyValuePattern @ { "model" -> name_String, "type" -> "ChatCompletion" } ] := name;
extractModelNames[ KeyValuePattern[ "type" -> _ ] ] := Nothing;
extractModelNames[ name_String ] := name;
extractModelNames // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*OpenAI Models*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getModelList*)
getModelList // beginDefinition;

(* NOTE: This function is also called in UI.wl *)
getModelList[ ] := getModelList @ toAPIKey @ Automatic;

getModelList[ key_String ] := getModelList[ key, Hash @ key ];

getModelList[ Missing[ "DialogInputNotAllowed" ] ] := $fallbackModelList;

getModelList[ key_String, hash_Integer ] :=
    Module[ { resp },
        resp = URLExecute[
            HTTPRequest[
                "https://api.openai.com/v1/models",
                <| "Headers" -> <| "Content-Type" -> "application/json", "Authorization" -> "Bearer "<>key |> |>
            ],
            "RawJSON",
            Interactive -> False
        ];
        If[ FailureQ @ resp && StringStartsQ[ key, "org-", IgnoreCase -> True ],
            (*
                When viewing the account settings page on OpenAI's site, it describes the organization ID as something
                that's used in API requests, which may be confusing to someone who is looking for their API key and
                they come across this page first. This message is meant to catch these cases and steer the user in the
                right direction.

                TODO: When more services are supported, this should only apply when using an OpenAI endpoint.
            *)
            throwFailure[
                ChatbookAction::APIKeyOrganizationID,
                Hyperlink[ "https://platform.openai.com/account/api-keys" ],
                key
            ],
            getModelList[ hash, resp ]
        ]
    ];

(* Could not connect to the server (maybe server is down or no internet connection available) *)
getModelList[ hash_Integer, failure: Failure[ "ConnectionFailure", _ ] ] :=
    throwFailure[ ChatbookAction::ConnectionFailure, failure ];

(* Some other failure: *)
getModelList[ hash_Integer, failure_? FailureQ ] :=
    throwFailure[ ChatbookAction::ConnectionFailure2, failure ];

getModelList[ hash_, KeyValuePattern[ "data" -> data_ ] ] :=
    getModelList[ hash, data ];

getModelList[ hash_, models: { KeyValuePattern[ "id" -> _String ].. } ] :=
    Module[ { result },
        result = Cases[ models, KeyValuePattern[ "id" -> id_String ] :> id ];
        getModelList[ _String, hash ] = result;
        updateDynamics[ "Models" ];
        result
    ];

getModelList[ hash_, KeyValuePattern[ "error" -> as: KeyValuePattern[ "message" -> message_String ] ] ] :=
    Catch @ Module[ { newKey, newHash },
        If[ StringStartsQ[ message, "Incorrect API key" ] && Hash @ systemCredential[ "OPENAI_API_KEY" ] === hash,
            newKey = If[ TrueQ @ $dialogInputAllowed, apiKeyDialog[ ], Throw @ $fallbackModelList ];
            newHash = Hash @ newKey;
            If[ StringQ @ newKey && newHash =!= hash,
                getModelList[ newKey, newHash ],
                throwFailure[ ChatbookAction::BadResponseMessage, message, as ]
            ],
            throwFailure[ ChatbookAction::BadResponseMessage, message, as ]
        ]
    ];

getModelList // endDefinition;


$fallbackModelList = { "gpt-3.5-turbo", "gpt-3.5-turbo-16k", "gpt-4" };

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Model Utility Functions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatModelQ*)
chatModelQ // beginDefinition;
chatModelQ[ wordsPattern[ "instruct"|"realtime" ] ] := False;
chatModelQ[ wordsPattern[ StartOfString~~("gpt"|"ft:gpt"|"chatgpt-4o") ] ] := True;
chatModelQ[ _String ] := False;
chatModelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*modelName*)
modelName // beginDefinition;
modelName[ KeyValuePattern[ "Name" -> name_String ] ] := modelName @ name;
modelName[ name_String ] := toModelName @ name;
modelName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*serviceName*)
serviceName // beginDefinition;
serviceName[ KeyValuePattern[ "Model" -> model_ ] ] := serviceName @ model;
serviceName[ { service_String, _String | $$unspecified } ] := service;
serviceName[ KeyValuePattern[ "Service" -> service_String ] ] := service;
serviceName[ _String | _Association | $$unspecified ] := "OpenAI";
serviceName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toModelName*)
toModelName // beginDefinition;

toModelName[ KeyValuePattern[ "Model" -> model_ ] ] :=
    toModelName @ model;

toModelName[ KeyValuePattern @ { "Service" -> service_, "Name"|"Model" -> model_ } ] :=
    toModelName @ { service, model };

toModelName[ KeyValuePattern[ "Name"|"Model" -> model_ ] ] :=
    toModelName @ model;

toModelName[ { service_String, name_ } ] := toModelName @ name;

toModelName[ Automatic ] := Automatic;

toModelName[ name_String? StringQ ] := toModelName[ name ] =
    If[ StringMatchQ[ name, "ft:"~~__~~":"~~__ ],
        name,
        toModelName0 @ StringReplace[
            ToLowerCase @ StringReplace[
                name,
                a_? LowerCaseQ ~~ b_? UpperCaseQ :> a<>"-"<>b
            ],
            "gpt"~~n:$$modelVersion~~EndOfString :> "gpt-"<>n
        ]
    ];

toModelName[ missing_Missing ] :=
    missing;

toModelName // endDefinition;

toModelName0 // beginDefinition;
toModelName0[ "chat-gpt"|"chatgpt"|"gpt-3"|"gpt-3.5" ] := "gpt-3.5-turbo";
toModelName0[ name_String ] := StringReplace[ name, "gpt"~~n:DigitCharacter :> "gpt-"<>n ];
toModelName0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*snapshotModelQ*)
snapshotModelQ // beginDefinition;
snapshotModelQ[ model_ ] := snapshotModelQ[ model, modelNameData @ model ];
snapshotModelQ[ model_, KeyValuePattern[ "Date" -> date_ ] ] := modelDateSpecQ @ date;
snapshotModelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*fineTunedModelQ*)
fineTunedModelQ // beginDefinition;
fineTunedModelQ[ model_ ] := fineTunedModelQ[ model, modelNameData @ model ];
fineTunedModelQ[ model_, KeyValuePattern[ "FineTuned" -> bool: True|False ] ] := bool;
fineTunedModelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*multimodalModelQ*)
(* FIXME: this should be a queryable property from LLMServices: *)
multimodalModelQ // beginDefinition;

multimodalModelQ[ KeyValuePattern[ "Multimodal" -> multimodal_ ] ] :=
    TrueQ @ multimodal;

multimodalModelQ[ "gpt-4-turbo" ] :=
    True;

multimodalModelQ[ name_String? StringQ ] /; StringStartsQ[ name, "claude-3" ] :=
    True;

multimodalModelQ[ name_String? StringQ ] /; StringStartsQ[ name, "gpt-4o"|"gpt-4o-mini"|"chatgpt-4o" ] :=
    True;

multimodalModelQ[ name_String? StringQ ] /; StringStartsQ[ name, "gpt-4-turbo-" ] :=
    StringMatchQ[ name, "gpt-4-turbo-"~~DatePattern @ { "Year", "Month", "Day" } ];

multimodalModelQ[ name_String? StringQ ] :=
    StringContainsQ[ toModelName @ name, WordBoundary~~"vision"~~WordBoundary, IgnoreCase -> True ];

multimodalModelQ[ Automatic ] :=
    False;

multimodalModelQ[ other_ ] :=
    With[ { name = toModelName @ other },
        multimodalModelQ @ name /; MatchQ[ name, _String|Automatic ]
    ];

multimodalModelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*modelNameData*)
modelNameData // beginDefinition;

modelNameData[ data: KeyValuePattern @ {
    "Name"           -> _String,
    "BaseID"         -> _String,
    "BaseName"       -> _String,
    "Date"           -> _? modelDateSpecQ | None,
    "Preview"        -> True|False,
    "Family"         -> _String|None,
    "FineTuned"      -> True|False,
    "FineTuneName"   -> _String|None,
    "Organization"   -> _String|None,
    "FineTuneID"     -> _String|None,
    "CheckpointStep" -> _Integer|None
} ] := modelNameData[ data ] = KeySort @ data;

modelNameData[ as: KeyValuePattern[ "Name" -> name_String ] ] :=
    <| modelNameData @ name, DeleteCases[ as, $$unspecified|None ] |>;

modelNameData[ model0_ ] := Enclose[
    Module[ { model, defaults, data },

        model = ConfirmBy[ toModelName @ model0, StringQ, "Model" ];

        defaults = <|
            "Name"           -> model,
            "BaseID"         -> makeBaseID @ model,
            "Date"           -> None,
            "Preview"        -> False,
            "Family"         -> None,
            "FineTuned"      -> False,
            "FineTuneName"   -> None,
            "Organization"   -> None,
            "FineTuneID"     -> None,
            "CheckpointStep" -> None
        |>;

        data = ConfirmBy[
            If[ StringMatchQ[ model, "ft:" ~~ __ ~~ ":" ~~ __ ],
                fineTunedModelNameData @ model,
                modelNameData0 @ model
            ],
            AssociationQ,
            "Data"
        ];

        data = <| defaults, data |>;
        data[ "DisplayName" ] = ConfirmBy[ createModelDisplayName @ data, StringQ, "DisplayName" ];
        data[ "Family" ] = ConfirmMatch[ chooseModelFamily @ data, _String | None, "Family" ];
        data //= KeySort;

        modelNameData[ model0 ] = ConfirmBy[ data, AssociationQ, "FullData" ]
    ],
    throwInternalFailure
];

modelNameData // endDefinition;


modelNameData0 // beginDefinition;

modelNameData0[ model_String ] /; StringContainsQ[ model, "/" ] := Enclose[
    Module[ { parts, before, data },
        parts = StringSplit[ model, "/" ];
        before = StringRiffle[ capitalize @ Most @ parts, "/" ];
        data = ConfirmBy[ modelNameData @ Last @ parts, AssociationQ, "Data" ];
        data[ "Name" ] = model;
        data[ "BaseName" ] = before <> "/" <> ConfirmBy[ data[ "BaseName" ], StringQ, "BaseName" ];
        data
    ],
    throwInternalFailure
];

modelNameData0[ model_String ] :=
    modelNameData0 @ StringSplit[
        StringReplace[ model, "claude-"~~a:DigitCharacter..~~"-"~~b:DigitCharacter.. :> "claude-"<>a<>"."<>b ],
        "-"|" "
    ];

modelNameData0[ { before___, "chatgpt", after___ } ] :=
    modelNameData0 @ { before, "ChatGPT", after };

modelNameData0[ { "gpt", rest___ } ] :=
    modelNameData0 @ { "GPT", rest };

modelNameData0[ { before__, s_String } ] :=
    With[ { date = modelDate @ s },
        <| "Date" -> date, modelNameData0 @ { before } |> /; modelDateSpecQ @ date
    ];

modelNameData0[ { before__, y_String, m_String, d_String } ] :=
    With[ { date = StringRiffle[ { y, m, d }, "-" ] },
        <| "Date" -> DateObject @ date, modelNameData0 @ { before } |> /;
            StringMatchQ[ date, DatePattern @ { "Year", "Month", "Day" } ]
    ];

modelNameData0[ { before__, "preview" } ] :=
    <| "Preview" -> True, modelNameData0 @ { before } |>;

modelNameData0[ { before__, s_String, "vision" } ] :=
    With[ { date = modelDate @ s },
        <| "Date" -> date, modelNameData0 @ { before, "vision" } |> /; modelDateSpecQ @ date
    ];

modelNameData0[ { "GPT", version_String, rest___ } ] /; StringStartsQ[ version, DigitCharacter.. ] :=
    modelNameData0 @ { "GPT-"<>version, rest };

modelNameData0[ { "GPT-4o", rest___ } ] :=
    modelNameData0 @ { "GPT-4", "Omni", rest };

modelNameData0[ { before___, gpt_String, "4o", after___ } ] /; StringEndsQ[ gpt, "gpt", IgnoreCase -> True ] :=
    modelNameData0 @ { before, gpt<>"-4", "Omni", after };

modelNameData0[ { "claude", class_, a_String, b_String, after___ } ] /;
    And @@ StringMatchQ[ { a, b }, DigitCharacter ] :=
        modelNameData0 @ { "claude", class, a<>"."<>b, after };

modelNameData0[ parts: { __String } ] :=
	<|
        "BaseID"   -> makeBaseID @ StringRiffle @ capitalize @ parts,
        "BaseName" -> StringRiffle @ capitalize @ parts
    |>;

modelNameData0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeBaseID*)
makeBaseID // beginDefinition;

makeBaseID[ name_String ] /; StringContainsQ[ name, "/" ] :=
    StringRiffle[ makeBaseID /@ StringSplit[ name, "/" ], "/" ];

makeBaseID[ name_String ] := StringDelete[
    StringDelete[
        StringRiffle @ capitalize @ StringSplit[
            StringReplace[
                StringDelete[ name, WordBoundary~~("1.0"|"001")~~WordBoundary ],
                WordBoundary ~~ v: DigitCharacter.. ~~ ".0" ~~ WordBoundary :> v
            ],
            Except[ WordCharacter ]
        ],
        {
            WordBoundary~~DigitCharacter..~~("b"|"k")~~WordBoundary
        },
        IgnoreCase -> True
    ],
    Except[ WordCharacter ]
];

makeBaseID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*capitalize*)
capitalize // beginDefinition;
capitalize[ { } ] := { };
capitalize[ str: _String | { __String } ] := StringReplace[ Capitalize @ str, $capitalizeRules, IgnoreCase -> True ];
capitalize // endDefinition;

$capitalizeRules = MapAt[
    WordBoundary ~~ # ~~ WordBoundary &,
    {
        "ai"         -> "AI",
        "dbrx"       -> "Databricks",
        "dpo"        -> "DPO",
        "hf"         -> "HF",
        "llama"      -> "Llama",
        "llm"        -> "LLM",
        "lm"         -> "LM",
        "moonshotAI" -> "MoonshotAI",
        "vl"         -> "VL"
    },
    { All, 1 }
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseModelFamily*)
$$version         = ("v"|"") ~~ DigitCharacter.. ~~ Repeated[ "." ~~ DigitCharacter.., { 0, Infinity } ];
$$parameterCount0 = DigitCharacter.. ~~ Repeated[ "." ~~ DigitCharacter.., { 0, Infinity } ] ~~ ("b"|"m"|"");
$$parameterCount  = ((DigitCharacter.. ~~ "x") | "") ~~ $$parameterCount0;
$$versionOrParams = $$version | $$parameterCount | "";

chooseModelFamily // beginDefinition;

chooseModelFamily[ as_Association ] :=
    With[ { s = chooseModelFamily @ as[ "Name" ] },
        If[ StringQ @ s,
            s,
            FixedPoint[
                StringDelete[
                    {
                        Except[ WordCharacter ],
                        "Mini",
                        "Nano",
                        "Turbo",
                        "Pro",
                        DigitCharacter..~~"k"~~EndOfString,
                        "00"~~DigitCharacter~~EndOfString,
                        "Nightly"~~EndOfString,
                        "Tuning"~~EndOfString,
                        "Hf"~~EndOfString
                    }
                ],
                as[ "BaseID" ]
            ]
        ]
    ];

chooseModelFamily[ name_String ] :=
    chooseModelFamily[ name ] = chooseModelFamily0 @ name;

chooseModelFamily // endDefinition;

chooseModelFamily0 // beginDefinition;

chooseModelFamily0[ wordsPattern[ { "GPT", "5.1", ___ } ] ] := "GPT51";
chooseModelFamily0[ wordsPattern[ { "GPT", "5.2", ___ } ] ] := "GPT52";
chooseModelFamily0[ wordsPattern[ { "GPT", "5.3", "Chat", ___ } ] ] := "GPT53Chat";
chooseModelFamily0[ wordsPattern[ { "GPT", "5.3", ___ } ] ] := "GPT53";
chooseModelFamily0[ wordsPattern[ { "GPT", "5.4", ___ } ] ] := "GPT54Plus";
(* These gpt-6 models can turn reasoning off, so they also work without the responses endpoint, as gpt-5.4 does.
   TODO: Move them to "GPT6Plus" when they no longer need to work without that endpoint (the released paclets don't
         support it). With it, they repeat tool calls with the hybrid method and do better with native tool calls. *)
chooseModelFamily0[ wordsPattern[ { "GPT", "6", "Sol"|"Luna", ___ } ] ] := "GPT54Plus";
chooseModelFamily0[ wordsPattern[ { "GPT", "6.1", "Terra", ___ } ] ] := "GPT54Plus";
chooseModelFamily0[ wordsPattern[ { "GPT", v: NumberString /; ToExpression[ v ] >= 6, ___ } ] ] := "GPT6Plus";
chooseModelFamily0[ wordsPattern[ { "GPT", v: NumberString /; ToExpression[ v ] >= 5.6, ___ } ] ] := "GPT56Plus";
chooseModelFamily0[ wordsPattern[ { "GPT", v: NumberString /; ToExpression[ v ] >= 5.4, ___ } ] ] := "GPT54Plus";
chooseModelFamily0[ wordsPattern[ { "GPT", "5", ___ } ] ] := "GPT5";

chooseModelFamily0[ wordsPattern[ { "Claude", "2.0"|"2.1" } ] ] := "Claude2";
chooseModelFamily0[ wordsPattern[ { "Claude", "3", ___ } ] ] := "Claude3";
chooseModelFamily0[ wordsPattern[ { "Claude", "Opus", "4", "7"|"8", ___ } ] ] := "ClaudeOpus47Plus";
chooseModelFamily0[ wordsPattern[ { "Claude", "Haiku"|"Sonnet"|"Opus", "4", ___ } ] ] := "Claude4";
chooseModelFamily0[ wordsPattern[ { "Claude", "Haiku"|"Sonnet"|"Opus"|"Fable", "5", ___ } ] ] := "Claude5";

chooseModelFamily0[ wordsPattern[ { "Gemini", "2", ___ } ] ] := "Gemini2";
chooseModelFamily0[ wordsPattern[ { "Gemini", "3", ___ } ] ] := "Gemini3";

chooseModelFamily0[ wordsPattern[ { "DeepSeek", ___, "Chat"    , $$versionOrParams } ] ] := "DeepSeekChat";
chooseModelFamily0[ wordsPattern[ { "DeepSeek", ___, "V3"      , $$versionOrParams } ] ] := "DeepSeekChat";
chooseModelFamily0[ wordsPattern[ { "DeepSeek", ___, "Reasoner", $$versionOrParams } ] ] := "DeepSeekReasoner";
chooseModelFamily0[ wordsPattern[ { "DeepSeek", ___, "R1"      , $$versionOrParams } ] ] := "DeepSeekReasoner";
chooseModelFamily0[ wordsPattern[ { "DeepSeek", ___, "Coder"   , $$versionOrParams } ] ] := "DeepSeekCoder";
chooseModelFamily0[ wordsPattern[ { "DeepSeek", $$version, "Flash" } ] ] := "DeepSeekFlash";

chooseModelFamily0[ wordsPattern[ { "Grok", "3", ___ } ] ] := "Grok3";
chooseModelFamily0[ wordsPattern[ { "Grok", "4.2" | "4.20", ___ } ] ] := "Grok42";
chooseModelFamily0[ wordsPattern[ { "Grok", "4", ___ } ] ] := "Grok4";

chooseModelFamily0[ wordsPattern[ "Phi"       ~~ $$versionOrParams ] ] := "Phi";
chooseModelFamily0[ wordsPattern[ "Gemma"     ~~ $$versionOrParams ] ] := "Gemma";
chooseModelFamily0[ wordsPattern[ "CodeGemma" ~~ $$versionOrParams ] ] := "Gemma";
chooseModelFamily0[ wordsPattern[ "Qwen"      ~~ $$versionOrParams ] ] := "Qwen";
chooseModelFamily0[ wordsPattern[ "Nemotron"  ~~ $$versionOrParams ] ] := "Nemotron";
chooseModelFamily0[ wordsPattern[ "Mistral"   ~~ $$versionOrParams ] ] := "Mistral";
chooseModelFamily0[ wordsPattern[ "Mixtral"   ~~ $$versionOrParams ] ] := "Mistral";

chooseModelFamily0[ wordsPattern[ { ___, "Kimi", "K2.5", ___ } ] ] := "KimiK25";

chooseModelFamily0[ _String ] := None;

chooseModelFamily0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*modelDateSpecQ*)
modelDateSpecQ // beginDefinition;
modelDateSpecQ[ date_DateObject ] := DateObjectQ @ date;
modelDateSpecQ[ "Latest" ] := True;
modelDateSpecQ[ _ ] := False
modelDateSpecQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createModelDisplayName*)
createModelDisplayName // beginDefinition;

createModelDisplayName[ KeyValuePattern @ {
    "BaseName"       -> base_String,
    "Date"           -> date0_,
    "Preview"        -> preview0_,
    "Organization"   -> org0_,
    "FineTuneName"   -> name0_,
    "FineTuneID"     -> id0_,
    "CheckpointStep" -> step0_
} ] :=
    Module[ { date, preview, id, org, ftName, ftID, step },

        date    = Replace[ modelDateString @ date0, Except[ _String? StringQ ] -> Nothing ];
        preview = If[ TrueQ @ preview0, "(Preview)", Nothing ];
        id      = If[ StringQ @ id0 && id0 =!= "", id0, Nothing ];
        org     = If[ StringQ @ org0 && ! MatchQ[ org0, ""|"personal" ], org0, Nothing ];
        ftName  = If[ StringQ @ name0 && name0 =!= "", name0, Nothing ];
        step    = If[ IntegerQ @ step0, ToString @ step0, Nothing ];

        If[ StringQ @ step, id = id <> ":" <> step ];

        ftID = Which[
            StringQ @ ftName && StringQ @ org, "(" <> StringRiffle[ { org, ftName }, ":" ] <> ")",
            StringQ @ id || StringQ @ org, "(" <> StringRiffle[ { org, ftName, id }, ":" ] <> ")",
            True, Nothing
        ];

        If[ StringQ @ ftID, date = Nothing ];

        FixedPoint[
            StringReplace[
                {
                    ") (Preview)"      -> " Preview)",
                    ") ("              -> ", ",
                    "Qw Q"             -> "QwQ",
                    "Meta-Llama/"      -> "Meta/",
                    "Meta Llama Llama" -> "Meta/Llama",
                    "Meta/Meta "       -> "Meta/",
                    "Deepseek-AI/"     -> "DeepSeek/",
                    "Mistralai/"       -> "Mistral/"
                }
            ],
            StringRiffle[ { base, date, preview, ftID }, " " ]
        ]
    ];

createModelDisplayName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*modelDateString*)
modelDateString // beginDefinition;
modelDateString[ None ] := None;
modelDateString[ "Latest" ] := "(Latest)";
modelDateString[ date_DateObject ] := modelDateString[ date, Quiet @ DateString[ date, "LocaleDateShort" ] ];
modelDateString[ date_DateObject, string_String ] := "(" <> string <> ")";
modelDateString[ date_DateObject, _ ] := With[ { s = DateString @ date }, modelDateString[ date, s ] /; StringQ @ s ];
modelDateString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fineTunedModelNameData*)
fineTunedModelNameData // beginDefinition;

fineTunedModelNameData[ name_String ] :=
    fineTunedModelNameData @ StringSplit[ name, ":" ];

fineTunedModelNameData[ { before__String, step_String } ] /; StringMatchQ[ step, "ckpt-step-"~~DigitCharacter.. ] := <|
    fineTunedModelNameData @ { before },
    "CheckpointStep" -> ToExpression @ StringDelete[ step, "ckpt-step-" ]
|>;

fineTunedModelNameData[ { "ft", model_, org_, name_, id_ } ] := <|
    modelNameData0 @ model,
    "CheckpointStep" -> None,
    "Organization"   -> org,
    "FineTuneID"     -> id,
    "FineTuneName"   -> name,
    "FineTuned"      -> True
|>;

fineTunedModelNameData[ { "ft", rest__String } ] :=
    fineTunedModelNameData @ { rest };

fineTunedModelNameData[ other: { __String } ] := <|
    modelNameData0 @ StringRiffle[ other, ":" ],
    "FineTuned" -> True
|>;

fineTunedModelNameData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*modelDisplayName*)
modelDisplayName // beginDefinition;
modelDisplayName[ model_ ] := modelDisplayName[ model, modelNameData @ model ];
modelDisplayName[ model_, KeyValuePattern[ "DisplayName" -> name_String ] ] := name;
modelDisplayName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*modelDate*)
modelDate // beginDefinition;

modelDate[ KeyValuePattern[ "Date" -> date_? modelDateSpecQ ] ] :=
    date;

modelDate[ KeyValuePattern[ "Name" -> name_String ] ] :=
    modelDate @ name;

modelDate[ model_String ] := modelDate[ model ] =
    modelDate @ StringSplit[ model, "-"|" " ];

modelDate[ { ___, "latest" } ] :=
    "Latest";

(* Hack for OpenAI's poor choice of 4 digit dates: *)
modelDate[ { ___, "0125" } ] :=
    DateObject @ { 2024, 1, 25 };

modelDate[ { ___, date_String } ] /; StringMatchQ[ date, Repeated[ DigitCharacter, { 4 } ] ] :=
    DateObject @ Flatten @ { 2023, ToExpression @ StringPartition[ date, 2 ] };

modelDate[ { ___, date_String } ] /; StringMatchQ[ date, Repeated[ DigitCharacter, { 8 } ] ] :=
    DateObject @ StringInsert[ date, "-", { 5, 7 } ];

modelDate[ { ___, y_String, m_String, d_String } ] :=
    With[ { date = StringRiffle[ { y, m, d }, "-" ] },
        DateObject @ StringRiffle[ { y, m, d }, "-" ] /; StringMatchQ[ date, DatePattern @ { "Year", "Month", "Day" } ]
    ];

modelDate[ { ___String } ] :=
    None;

modelDate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*modelIcon*)
modelIcon // beginDefinition;

modelIcon[ KeyValuePattern[ "Icon" -> icon_ ] ] :=
    icon;

modelIcon[ KeyValuePattern @ { "Name" -> name_String, "Service" -> service_String } ] :=
    Replace[ modelIcon @ name, $defaultModelIcon :> serviceIcon @ service ];

modelIcon[ KeyValuePattern[ "Name" -> name_String ] ] :=
    modelIcon @ name;

modelIcon[ name0_String ] :=
    With[ { name = toModelName @ name0 }, modelIcon @ name /; name =!= name0 ];

modelIcon[ name_String ] /; StringStartsQ[ name, "ft:" ] :=
    modelIcon @ StringDelete[ name, StartOfString~~"ft:" ];

modelIcon[ gpt_String ] /; StringStartsQ[ gpt, "gpt-3.5" ] :=
    Dynamic @ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ModelGPT35" ];

modelIcon[ gpt_String ] /; StringStartsQ[ gpt, "gpt-4"|"chatgpt-4" ] :=
    Dynamic @ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ModelGPT4" ];

modelIcon[ name_String ] :=
    $defaultModelIcon;

modelIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*standardizeModelData*)
standardizeModelData // beginDefinition;

standardizeModelData[ list_List ] :=
    Flatten[ standardizeModelData /@ list ];

standardizeModelData[ name_String ] := standardizeModelData[ name ] =
    standardizeModelData @ <| "Name" -> name |>;

standardizeModelData[ model: KeyValuePattern @ { } ] :=
    standardizeModelData[ model ] = KeySort @ <|
        modelNameData @ model,
        "Date"          -> modelDate @ model,
        "DisplayName"   -> modelDisplayName @ model,
        "FineTuned"     -> fineTunedModelQ @ model,
        "Icon"          -> modelIcon @ model,
        "Multimodal"    -> multimodalModelQ @ model,
        "Name"          -> modelName @ model,
        "Snapshot"      -> snapshotModelQ @ model,
        model,
        "ResolvedModel" -> True
    |>;

standardizeModelData[ service_String, models_List ] :=
    standardizeModelData[ service, # ] & /@ models;

standardizeModelData[ service_String, model_String ] :=
    standardizeModelData @ <| "Service" -> service, "Name" -> model |>;

standardizeModelData[ service_String, model_ ] :=
    With[ { as = standardizeModelData @ model },
        (standardizeModelData[ service, model ] = <| "Service" -> service, as |>) /; AssociationQ @ as
    ];

standardizeModelData[ KeyValuePattern[ "Service" -> service_String ], model_ ] :=
    standardizeModelData[ service, model ];

standardizeModelData[ $$unspecified ] :=
    With[ { model = $DefaultModel },
        standardizeModelData @ model /; MatchQ[ model, Except[ $$unspecified ] ]
    ];

standardizeModelData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chooseDefaultModelName*)
(*
    Choose a default initial model according to the following rules:
        1. If the service name is the same as the one in $DefaultModel, use the model name in $DefaultModel.
        2. If the registered service specifies a "DefaultModel" property, we'll use that.
        3. Otherwise, give Automatic to let the service connection logic handle it.
*)
chooseDefaultModelName // beginDefinition;
chooseDefaultModelName[ service_String ] /; service === $DefaultModel[ "Service" ] := $DefaultModel[ "Name" ];
chooseDefaultModelName[ service_String ] := chooseDefaultModelName @ $availableServices @ service;
chooseDefaultModelName[ KeyValuePattern[ "DefaultModel" -> model_ ] ] := toModelName @ model;
chooseDefaultModelName[ service_ ] := Automatic;
chooseDefaultModelName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resolveFullModelSpec*)
resolveFullModelSpec // beginDefinition;

resolveFullModelSpec[ model: KeyValuePattern[ "ResolvedModel" -> True ] ] :=
    model;

resolveFullModelSpec[ settings: KeyValuePattern[ "Model" -> model_ ] ] :=
    resolveFullModelSpec @ model;

resolveFullModelSpec[ { service_String, name_ } ] :=
    resolveFullModelSpec @ <| "Service" -> service, "Name" -> name |>;

(* A model name without a service (e.g. "Model" -> "gpt-4" from SetModel or older chat notebooks) is an OpenAI model,
   the same as in serviceName and the model menu: *)
resolveFullModelSpec[ name_String ] :=
    resolveFullModelSpec @ { "OpenAI", name };

resolveFullModelSpec[ model: KeyValuePattern @ { "Service" -> "LLMKit", "Name" -> $$unspecified } ] :=
    standardizeModelData @ <|
        model,
        "Service"        -> $defaultLLMKitService,
        "Name"           -> $defaultLLMKitModelName,
        "Authentication" -> "LLMKit"
    |>;

resolveFullModelSpec[ model: KeyValuePattern[ "Service" -> "LLMKit" ] ] :=
    standardizeModelData @ <|
        model,
        "Service"        -> $defaultLLMKitService,
        "Authentication" -> "LLMKit"
    |>;

resolveFullModelSpec[ model: KeyValuePattern @ { "Service" -> service_String, "Name" -> Automatic } ] := Enclose[
    Catch @ Module[ { default },
        default = ConfirmMatch[ chooseDefaultModelName @ service, Automatic | _String, "Default" ];
        If[ StringQ @ default, Throw @ standardizeModelData @ <| model, "Name" -> default |> ];
        model
    ],
    throwInternalFailure
];

(* An explicit "Model" -> Automatic means $DefaultModel, the same as an unset "Model": *)
resolveFullModelSpec[ $$unspecified ] :=
    With[ { model = $DefaultModel },
        resolveFullModelSpec @ model /; ! MatchQ[ model, $$unspecified ]
    ];

resolveFullModelSpec[ model_ ] :=
    With[ { spec = standardizeModelData @ model },
        spec /; AssociationQ @ spec
    ];

resolveFullModelSpec // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SetModel*)
Options[ SetModel ] = { "SetLLMEvaluator" -> True }

SetModel[ args___ ] := Catch[ setModel[ args ], "SetModel" ]

setModel[ model_, opts:OptionsPattern[ SetModel ] ] := setModel[ $FrontEndSession, model, opts ]

setModel[ scope_, model_Association, opts:OptionsPattern[ SetModel ] ] := (
    If[ TrueQ[ OptionValue[ "SetLLMEvaluator" ] ],
        System`$LLMEvaluator = System`LLMConfiguration[ System`$LLMEvaluator, model ];
    ];
    setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, Join[
        Replace[ CurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" } ], Except[ _Association ] -> <||>, { 0 } ],
        model ]
    ]
)

setModel[ scope_, name_String, opts:OptionsPattern[ SetModel ] ] := Enclose[ With[ { model = ConfirmBy[ standardizeModelName[ name ], StringQ ] },
    If[ TrueQ[ OptionValue[ "SetLLMEvaluator" ] ],
        System`$LLMEvaluator = System`LLMConfiguration[ System`$LLMEvaluator, <| "Model" -> model |> ];
    ];
    setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings", "Model" }, model ]
]
]

setModel[ ___ ] := $Failed

standardizeModelName[ gpt4_String  ] := "gpt-4" /; StringMatchQ[ StringDelete[ gpt4, WhitespaceCharacter | "-" | "_" ], "gpt4", IgnoreCase -> True ]
standardizeModelName[ gpt35_String ] := "gpt-3.5-turbo" /; StringMatchQ[ StringDelete[ gpt35, WhitespaceCharacter | "-" | "_" ], "gpt3.5" | "gpt3.5turbo", IgnoreCase -> True ]
standardizeModelName[ name_String  ] := name

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];
