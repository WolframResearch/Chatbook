(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Tools`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$expressionSchemes = { "attachment", "audio", "dynamic", "expression", "video" };
$$expressionScheme = Alternatives @@ $expressionSchemes;

$$expressionURIKey := "content-" ~~ Repeated[ LetterCharacter|DigitCharacter, $tinyHashLength ];

$attachmentTypes     = { "Expressions", "ToolCalls", "Reasoning" };
$$attachmentProperty = Alternatives @@ $attachmentTypes;

$attachments = <| |>;

$$attachmentURI := $$expressionScheme ~~ "://" ~~ $$expressionURIKey;

(* The address of an image link that GetExpressionURI can resolve: a scheme and the key, or the key alone *)
$$expressionURIAddress := Repeated[ LetterCharacter.. ~~ "://", { 0, 1 } ] ~~ $$expressionURIKey;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FormatToolResponse*)
FormatToolResponse // ClearAll;
FormatToolResponse[ response_ ] := makeToolResponseString @ response;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeToolResponseString*)
makeToolResponseString // beginDefinition;

makeToolResponseString[ failure_Failure ] := makeFailureString @ failure;

makeToolResponseString[ expr_? simpleResultQ ] :=
    With[ { string = fixLineEndings @ TextString @ expr },
        If[ StringLength @ string < $toolResultStringLength,
            If[ StringContainsQ[ string, "\n" ], "\n" <> string, string ],
            StringJoin[
                "\n",
                fixLineEndings @ ToString[
                    Unevaluated @ Short[ expr, Floor[ $toolResultStringLength / 100 ] ],
                    OutputForm,
                    PageWidth -> 100
                ],
                "\n\n\n",
                makeExpressionURI[ "expression", "Formatted Result", Unevaluated @ expr ]
            ]
        ]
    ];

makeToolResponseString[ expr_ ] := makeExpressionURI @ expr;

makeToolResponseString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*MakeExpressionURI*)
MakeExpressionURI // ClearAll;
MakeExpressionURI[ args___, expr_ ] := makeExpressionURI[ args, Unevaluated @ expr ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeExpressionURI*)
makeExpressionURI // beginDefinition;

makeExpressionURI[ expr_ ] :=
    makeExpressionURI[ Automatic, Unevaluated @ expr ];

makeExpressionURI[ label_, expr_ ] :=
    makeExpressionURI[ Automatic, label, Unevaluated @ expr ];

makeExpressionURI[ Automatic, label_, expr_ ] :=
    makeExpressionURI[ expressionURIScheme @ expr, label, Unevaluated @ expr ];

makeExpressionURI[ scheme_, Automatic, expr_ ] :=
    makeExpressionURI[ scheme, expressionURILabel @ expr, Unevaluated @ expr ];

(* Every URI is made here or in previewExpressionURI, so this is where a chat gets the base prompt component that tells
   the model how to use them. Outside of a chat, the component is collected in a global that chats don't read. *)
makeExpressionURI[ scheme_, label_, expr_ ] :=
    With[ { id = "content-" <> tinyHash @ Unevaluated @ expr },
        $attachments[ id ] = expandMarkdownExpressions @ HoldComplete @ expr;
        needsBasePrompt[ "ExpressionURIs" ];
        "![" <> TextString @ label <> "](" <> TextString @ scheme <> "://" <> id <> ")"
    ];

makeExpressionURI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandMarkdownExpressions*)
expandMarkdownExpressions // beginDefinition;

expandMarkdownExpressions[ expr_ ] := ReplaceRepeated[
    expr,
    {
        markdownExpression[ uri_String ] :> RuleCondition @ GetExpressionURI[ uri, heldMarkdownExpression ],
        heldMarkdownExpression[ e___ ] :> e
    }
];

expandMarkdownExpressions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*markdownExpression*)
markdownExpression // ClearAll;

Scan[
    Function[ markdownExpression /: Format[ markdownExpression[ str_String ], # ] := OutputForm @ str ],
    $OutputForms
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*heldMarkdownExpression*)
heldMarkdownExpression // ClearAll;
heldMarkdownExpression // Attributes = { HoldAllComplete };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expressionURIScheme*)
expressionURIScheme // beginDefinition;
expressionURIScheme // Attributes = { HoldAllComplete };
expressionURIScheme[ _Video ] := "video";
expressionURIScheme[ _Audio ] := "audio";
expressionURIScheme[ _Manipulate|_DynamicModule|_Dynamic ] := "dynamic";
expressionURIScheme[ gfx_ ] /; graphicsQ @ Unevaluated @ gfx := "attachment";
expressionURIScheme[ _ ] := "expression";
expressionURIScheme // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expressionURILabel*)
expressionURILabel // beginDefinition;
expressionURILabel // Attributes = { HoldAllComplete };

(* Audio *)
expressionURILabel[ Audio[ path_String, ___ ] ] := "Audio Player: " <> path;
expressionURILabel[ Audio[ File[ path_String ], ___ ] ] := "Audio Player: " <> path;
expressionURILabel[ _Audio ] := "Embedded Audio Player";

(* Video *)
expressionURILabel[ Video[ path_String, ___ ] ] := "Video Player: " <> path;
expressionURILabel[ Video[ File[ path_String ], ___ ] ] := "Video Player: " <> path;
expressionURILabel[ _Video ] := "Embedded Video Player";

(* Dynamic *)
expressionURILabel[ _Manipulate ] := "Embedded Interactive Content";

(* Graphics *)
expressionURILabel[ _Graph|_Graph3D ] := "Graph";
expressionURILabel[ _Tree ] := "Tree";
expressionURILabel[ gfx_ ] /; graphicsQ @ Unevaluated @ gfx := "Image";

(* Data *)
expressionURILabel[ _List|_Association ] := "Data";

(* Other *)
expressionURILabel[ _ ] := "Content";

expressionURILabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dataPreviewLabel*)
dataPreviewLabel // beginDefinition;

(* The label of a link for a list of data: how many items of what kind ("numbers", "strings", "lists" or "items") it
   has, and the text of the first and the last few, with an ellipsis for the others in between, e.g.
   "List of 5,000 numbers: 31.4, 7.9, 22.6, 48.3, \[Ellipsis], 11.3, 44.1". A long item is cut to its first 20
   characters, and an item with a character that could end the label (here or in an attribute) is shown as an
   ellipsis, so the label stays short and is one label. *)
dataPreviewLabel[ count_Integer, kind_String, first: { ___String }, last: { ___String } ] := StringJoin[
    "List of ",
    ToString @ NumberForm[ count, DigitBlock -> 3, NumberSeparator -> "," ],
    " ",
    If[ count === 1, StringDrop[ kind, -1 ], kind ],
    ": ",
    StringRiffle[
        Join[
            dataPreviewItem /@ first,
            If[ Length @ first + Length @ last < count, { "\[Ellipsis]" }, { } ],
            dataPreviewItem /@ last
        ],
        ", "
    ]
];

dataPreviewLabel // endDefinition;


dataPreviewItem // beginDefinition;

dataPreviewItem[ item_String ] := Which[
    ! StringFreeQ[ item, { "[", "]", "<", "&", "'", "\n" } ], "\[Ellipsis]",
    StringLength @ item > 24, closedString[ StringTake[ item, 20 ] <> "\[Ellipsis]" ],
    True, item
];

dataPreviewItem // endDefinition;


(* An item that was cut in a string gets the quote that closes it: a quote that is left open would start a string for
   the reader of a cell body, which then could run past the end of the cell (see $blockRules in CellsFromString.wl) *)
closedString // beginDefinition;

closedString[ text_String ] :=
    If[ StringContainsQ[ StringDelete[ text, $$previewString ], "\"" ], text <> "\"", text ];

closedString // endDefinition;

$$previewString = RegularExpression[ "\"(?:[^\"\\\\]|\\\\.)*\"" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*previewExpressionURI*)
previewExpressionURI // beginDefinition;

(* A link for held code that is too long to be given as text (an iconized expression), with a short form of the code as
   its label. Its symbols are the ones that the code has when it is evaluated or written as text. The key is one
   character shorter than those of other links, which marks it as held code (see heldCodeURIQ), also in a saved chat that
   is opened in another session. *)
previewExpressionURI[ held_HoldComplete ] :=
    With[ { id = "content-" <> tinyHash[ held, $tinyHashLength - 1 ] },
        If[ ! KeyExistsQ[ $attachments, id ], $attachments[ id ] = withoutCellContext @ held ];
        needsBasePrompt[ "ExpressionURIs" ];
        "![" <> codePreview @ held <> "](expression://" <> id <> ")"
    ];

previewExpressionURI // endDefinition;


codePreview // beginDefinition;

(* The start and the end of the code, with the number of parts that are left out: {0.65, 0.15, 0.66, <<99996>>, 0.38}
   (with guillemets, since "<<" is code). A label can't hold brackets, so an ellipsis stands for the arguments of a
   function, and for anything else that could end the label or start a tag, and for linear syntax. *)
codePreview[ HoldComplete[ string_String ] ] /; StringLength @ string > $maxPreviewLength / 2 :=
    With[ { start = StringTake[ string, $maxPreviewLength / 2 - 1 ] <> "\[Ellipsis]" }, codePreview @ HoldComplete @ start ];

codePreview[ held_HoldComplete ] :=
    With[
        {
            text = StringReplace[
                StringReplace[
                    heldCodeString[ withoutMediaData @ held, TotalWidth -> $maxPreviewLength ],
                    {
                        "<<" ~~ n: DigitCharacter.. ~~ ">>" :> "\[LeftGuillemet]" <> n <> "\[RightGuillemet]",
                        RegularExpression[ "\\[(?:[^\\[\\]]++|(?R))*+\\]" ] -> "\[Ellipsis]"
                    }
                ],
                { "[" | "]" | "&" | "\n" | "\\!" | "\\*" -> "\[Ellipsis]", RegularExpression[ "<(?=[/!A-Za-z])" ] -> "\[Ellipsis]" }
            ]
        },
        (* A long number is not shortened: *)
        closedString @ If[ StringLength @ text > $maxPreviewLength, StringTake[ text, $maxPreviewLength ] <> "\[Ellipsis]", text ]
    ];

codePreview // endDefinition;


withoutMediaData // beginDefinition;

(* Only the heads of images and the like are in a preview, but ToString converts all of their data before it shortens
   the text. Other code is given back as it is, since a replacement would unpack its arrays: *)
withoutMediaData[ held_HoldComplete ] /; FreeQ[ held, $$mediaObject ] := held;
withoutMediaData[ held_HoldComplete ] := held /. media: $$mediaObject :> With[ { head = Head @ Unevaluated @ media }, head[ ] /; True ];

withoutMediaData // endDefinition;

$$mediaObject = _Image | _Image3D | _Audio | _Video | _NumericArray | _ByteArray;

$maxPreviewLength = 100;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GetExpressionURIs*)
GetExpressionURIs // ClearAll;
GetExpressionURIs // Options = { Tooltip -> Automatic };

GetExpressionURIs[ str_, opts: OptionsPattern[ ] ] :=
    GetExpressionURIs[ str, ## &, opts ];

(* Neither a link's label ($$linkLabel) nor its address ($$expressionURIAddress) can run into another link, so a stray
   "![", such as a link to a web address, doesn't take the text up to the next link with it. The condition leaves a link
   with an empty label as text: *)
GetExpressionURIs[ str_String, wrapper_, opts: OptionsPattern[ ] ] :=
    catchMine @ With[ { tooltip = OptionValue @ Tooltip },
        StringSplit[
            str,
            link: Shortest[ "![" ~~ $$linkLabel ~~ "](" ~~ $$expressionURIAddress ~~ ")" ] /; expressionURIQ @ link :>
                catchAlways @ GetExpressionURI[ link, wrapper, Tooltip -> tooltip ]
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*validExpressionURIQ*)
validExpressionURIQ // beginDefinition;
validExpressionURIQ[ str_String ] := validExpressionURIQ[ str, expressionURIKey @ str ];
validExpressionURIQ[ str_, key_String ] := KeyExistsQ[ $attachments, key ];
validExpressionURIQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*heldCodeURIQ*)
heldCodeURIQ // beginDefinition;

(* True for a link to an iconized expression of a notebook (see previewExpressionURI). It is code that may never have been
   evaluated, unlike the values and boxes of other links, so showing it to anyone must not evaluate it. *)
heldCodeURIQ[ uri_String ] := StringLength @ expressionURIKey @ uri === StringLength[ "content-" ] + $tinyHashLength - 1;
heldCodeURIQ[ _ ] := False;

heldCodeURIQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*expressionURIQ*)
expressionURIQ // beginDefinition;
expressionURIQ[ str_String ] := expressionURIKeyQ @ expressionURIKey @ str;
expressionURIQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*expressionURIKeyQ*)
expressionURIKeyQ // beginDefinition;
expressionURIKeyQ[ key_String ] := StringMatchQ[ key, $$expressionURIKey ];
expressionURIKeyQ[ _ ] := False;
expressionURIKeyQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*expressionURIKey*)
expressionURIKey // beginDefinition;

expressionURIKey[ str_String ] := expressionURIKey[ str ] = FixedPoint[
    StringDelete @ {
        StartOfString ~~ ("!["|"[") ~~ __ ~~ "](",
        StartOfString ~~ LetterCharacter.. ~~ "://",
        ")"~~EndOfString
    },
    str
];

expressionURIKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GetExpressionURI*)
GetExpressionURI // beginDefinition;
GetExpressionURI // Options = { Tooltip -> Automatic };

GetExpressionURI[ uri_, opts: OptionsPattern[ ] ] :=
    catchMine @ GetExpressionURI[ uri, If[ heldCodeURIQ @ uri, Defer, ## & ], opts ];

GetExpressionURI[ URL[ uri_ ], wrapper_, opts: OptionsPattern[ ] ] :=
    catchMine @ GetExpressionURI[ uri, wrapper, opts ];

GetExpressionURI[ uri_String, wrapper_, opts: OptionsPattern[ ] ] := catchMine @ Enclose[
    Module[ { held },
        held = ConfirmMatch[ getExpressionURI[ uri, OptionValue[ Tooltip ] ], _HoldComplete, "GetExpressionURI" ];
        wrapper @@ held
    ],
    throwInternalFailure
];

GetExpressionURI[ All, wrapper_, opts: OptionsPattern[ ] ] := catchMine @ Enclose[
    Module[ { attachments },
        attachments = ConfirmBy[ $attachments, AssociationQ, "Attachments" ];
        ConfirmAssert[ AllTrue[ attachments, MatchQ[ _HoldComplete ] ], "HeldAttachments" ];
        Replace[ attachments, HoldComplete[ a___ ] :> RuleCondition @ wrapper @ a, { 1 } ]
    ],
    throwInternalFailure
];

GetExpressionURI // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getExpressionURI*)
getExpressionURI // beginDefinition;
getExpressionURI[ uri_, tooltip_ ] := Block[ { $tooltip = tooltip }, getExpressionURI0 @ uri ];
getExpressionURI // endDefinition;


getExpressionURI0 // beginDefinition;

getExpressionURI0[ str_String ] :=
    Module[ { split },

        split = First[
            StringSplit[ str, "![" ~~ alt___ ~~ "](" ~~ url__ ~~ ")" :> { alt, StringReplace[ url, "\\/" -> "/" ] } ],
            $Failed
        ];

        getExpressionURI0 @@ split /; MatchQ[ split, { _String, _String } ]
    ];

getExpressionURI0[ uri_String ] := getExpressionURI0[ None, uri ];

getExpressionURI0[ tooltip_, uri_String? expressionURIKeyQ ] :=
    getExpressionURI0[ tooltip, uri, <| "Domain" -> uri |> ];

getExpressionURI0[ tooltip_, uri_String ] := getExpressionURI0[ tooltip, uri, URLParse @ uri ];

getExpressionURI0[ tooltip_, uri_, as: KeyValuePattern[ "Domain" -> key_? expressionURIKeyQ ] ] :=  Enclose[
    ConfirmMatch[ displayAttachment[ uri, tooltip, key ], _HoldComplete, "DisplayAttachment" ],
    throwInternalFailure
];

getExpressionURI0[ tooltip_, uri_String, as_ ] :=
    throwFailure[ "InvalidExpressionURI", uri ];

getExpressionURI0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*displayAttachment*)
displayAttachment // beginDefinition;

displayAttachment[ uri_, None, key_ ] :=
    getAttachment[ uri, key ];

displayAttachment[ uri_, tooltip_String, key_ ] := Enclose[
    Replace[
        ConfirmMatch[ getAttachment[ uri, key ], _HoldComplete, "GetAttachment" ],
        HoldComplete[ expr_ ] :>
            If[ TrueQ @ $tooltip,
                HoldComplete @ Tooltip[ expr, tooltip ],
                HoldComplete @ expr
            ]
    ],
    throwInternalFailure
];

displayAttachment // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getAttachment*)
getAttachment // beginDefinition;

getAttachment[ uri_String, key_String ] :=
    Lookup[ $attachments, key, throwFailure[ "URIUnavailable", uri ] ];

getAttachment // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GetAttachments*)
GetAttachments // beginDefinition;

GetAttachments[ ] :=
    GetAttachments[ None, All ];

GetAttachments[ prop: $$attachmentProperty ] :=
    GetAttachments[ None, prop ];

GetAttachments[ messages_ ] :=
    catchMine @ GetAttachments[ messages, All ];

GetAttachments[ messages: $$chatMessages|None, prop: $$attachmentProperty|All ] :=
    catchMine @ getAttachments[ messages, prop ];

GetAttachments[ content_, prop: $$attachmentProperty|All ] :=
    catchMine @ getAttachments[ ensureChatMessages @ content, prop ];

GetAttachments // endExportedDefinition;

(* TODO: this should identify expression and tool call keys from earlier sessions and give Missing[...] for those *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getAttachments*)
getAttachments // beginDefinition;

getAttachments[ messages_List, All ] := Enclose[
    Catch @ Module[ { allExprKeys, allToolKeys, string, exprKeys, toolKeys, exprs, toolCalls, reasoning },
        allExprKeys = ConfirmMatch[ Keys @ $attachments, { ___String }, "ExpressionKeys" ];
        allToolKeys = ConfirmMatch[ Keys @ $toolEvaluationResults, { ___String }, "ToolKeys" ];
        string = ConfirmBy[ messagesToString[ messages, "MessageTemplate" -> None ], StringQ, "String" ];
        exprKeys = DeleteDuplicates @ StringCases[ string, allExprKeys ];
        toolKeys = DeleteDuplicates @ StringCases[ string, "ENDRESULT("~~key:allToolKeys~~")" :> key ];
        exprs = ConfirmBy[ KeyTake[ $attachments, exprKeys ], AssociationQ, "Expressions" ];
        toolCalls = ConfirmBy[ KeyTake[ $toolEvaluationResults, toolKeys ], AssociationQ, "ToolCalls" ];
        reasoning = ConfirmBy[ KeyTake[ $reasoningData, reasoningIDs @ string ], AssociationQ, "Reasoning" ];
        <| "Expressions" -> exprs, "ToolCalls" -> toolCalls, "Reasoning" -> reasoning |>
    ],
    throwInternalFailure
];

getAttachments[ None, All ] := Enclose[
    <|
        "Expressions" -> ConfirmBy[ $attachments, AssociationQ, "Expressions" ],
        "ToolCalls"   -> ConfirmBy[ $toolEvaluationResults, AssociationQ, "ToolCalls" ],
        "Reasoning"   -> ConfirmBy[ $reasoningData, AssociationQ, "Reasoning" ]
    |>,
    throwInternalFailure
];

getAttachments[ messages_, prop: $$attachmentProperty ] := Enclose[
    ConfirmBy[ getAttachments[ messages, All ][ prop ], AssociationQ, "Result" ],
    throwInternalFailure
];

getAttachments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*LoadAttachments*)
LoadAttachments // beginDefinition;
LoadAttachments[ as_Association ] := catchMine @ LoadAttachments[ "Expressions", as ];
LoadAttachments[ type: $$attachmentProperty, as_Association ] := catchMine @ loadAttachments[ type, as ];
LoadAttachments // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*loadAttachments*)
loadAttachments // beginDefinition;

loadAttachments[ "Expressions", expressions_Association ] := Enclose[
    $attachments = ConfirmBy[ <| $attachments, expressions |>, AssociationQ, "Attachments" ],
    throwInternalFailure
];

loadAttachments[ "ToolCalls", toolCalls_Association ] := Enclose[
    $toolEvaluationResults = ConfirmBy[ <| $toolEvaluationResults, toolCalls |>, AssociationQ, "ToolCalls" ],
    throwInternalFailure
];

loadAttachments[ "Reasoning", reasoning_Association ] := Enclose[
    $reasoningData = ConfirmBy[ <| $reasoningData, reasoning |>, AssociationQ, "Reasoning" ],
    throwInternalFailure
];

loadAttachments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
