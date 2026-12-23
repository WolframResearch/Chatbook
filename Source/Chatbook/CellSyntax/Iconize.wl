(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Serialization`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ErrorUtils`" ];

(* The <Iconize> tag, which is how an LLM sees and writes iconized expressions (see docs/cell-syntax.md), in code
   blocks, in the code of the evaluator tool and in cells:

       Plot[Sin[x], {x, 0, 10}, <Iconize label='options'>PlotStyle -> Red, Filling -> Axis</Iconize>]

   The label is optional. The content is code: one or more arguments, or statements. Long content is a link to an
   expression URI. The same tag stands for what the AI folded and for what the user iconized.
   Serialization.wl loads this file, which shares its private context with the other files of the cell syntax. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)

(* The opening tag as a regular expression, in which "$1" is its attributes *)
$iconizeStart = "<Iconize\\b((?:'[^']*'|\"[^\"]*\"|[^>'\"])*)>";
$iconizeEnd   = "</Iconize\\s*>";

(* A whole tag, with the tag that closes it: a tag inside of another one has its own, and there are no tags in strings
   and comments. The pieces are the tag, its attributes, its content, and the next character if more code follows
   ("$4" is a group of $stringOrComment). *)
$iconizeTagRule := $iconizeTagRule = RegularExpression @ StringJoin[
    "(?i)(?<iconize>", $iconizeStart, "((?:[^\"(<]++|", $stringOrComment, "|(?&iconize)|(?!</?Iconize\\b)[\\s\\S])*+)", $iconizeEnd, ")(?=\\s*+([^,;)\\]}|]?))"
] :> iconizePiece[ "$1", "$2", "$3", "$5" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Reading Tags*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*replaceIconizeTags*)
replaceIconizeTags // beginDefinition;

(* Replaces the <Iconize> tags of code with the string that f gives for the label and the content of each *)
replaceIconizeTags[ code_String, f_ ] /; StringFreeQ[ code, "<Iconize", IgnoreCase -> True ] := code;

replaceIconizeTags[ code_String, f_ ] := StringJoin @ Replace[
    StringSplit[ code, { text: $$stringOrComment :> text, $iconizeTagRule } ],
    piece_iconizePiece :> f[ iconizeLabel @ piece, iconizeContent @ piece ] <> If[ needsSemicolonQ @ piece, " ;", "" ],
    { 1 }
];

replaceIconizeTags // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*iconizeLabel*)
iconizeLabel // beginDefinition;
iconizeLabel[ iconizePiece[ _, attributes_String, _, _ ] ] := Lookup[ tagAttributes @ attributes, "label", Automatic ];
iconizeLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*iconizeContent*)
iconizeContent // beginDefinition;

(* An icon inside of an icon has no use, so tags inside of the content are left out, and what they hold is kept.
   Not handled: an operator next to such a tag, which then groups with the start or the end of what it held. *)
iconizeContent[ iconizePiece[ _, _, content_String, _ ] ] := StringTrim @ StringReplace[
    content,
    { text: $$stringOrComment :> text, RegularExpression[ "(?i)" <> $iconizeStart <> "|" <> $iconizeEnd ] -> "" }
];

iconizeContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*needsSemicolonQ*)
needsSemicolonQ // beginDefinition;
(* The ";" of the last statement is inside of the tag (maybe with a comment after it), so code after the tag would be
   multiplied with it: *)
needsSemicolonQ[ piece: iconizePiece[ _, _, _, next_String ] ] := next =!= "" && StringEndsQ[
    StringReplace[ iconizeContent @ piece, text: $$stringOrComment :> If[ StringStartsQ[ text, "(" ], "", text ] ],
    ";" ~~ WhitespaceCharacter...
];
needsSemicolonQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*iconizedBoxes*)
iconizedBoxes // beginDefinition;

(* The boxes for a tag in a cell: the ones that CellToString wrote it for, or new ones. Nothing in them runs until the
   user evaluates the cell, so they are marked as content that is not checked for dynamic boxes. *)
iconizedBoxes[ piece: iconizePiece[ tag_String, __ ] ] :=
    originalOr[ tag, original @ iconizedBoxes[ iconizeLabel @ piece, iconizeContent @ piece ] ];

(* The code is parsed with a string in the place of each link, which the value of the link then replaces: *)
iconizedBoxes[ label_, content_String ] :=
    Module[ { parts, code },
        requireInertText[ StringRiffle[ { Replace[ label, Automatic -> "" ], content }, "\n" ], $$linearSyntax ];
        parts = StringSplit[ content, $codePieceRules ];
        Scan[ requireNoTag, Cases[ parts, _String ] ];
        code = StringJoin @ Replace[
            parts,
            {
                literal[ text_ ] :> text,
                uriPiece[ uri_ ] :> ToString[ uri, InputForm ],
                Except[ _String ] :> refuse[ "`1` has boxes in an <Iconize> tag, which can only hold code and links \
to expressions: `2`", quoted @ content ]
            },
            { 1 }
        ];
        Replace[
            ReplaceAll[
                Quiet @ ToExpression[ foldedCodeString[ label, code ], InputForm, HoldComplete ],
                Cases[ parts, uriPiece[ uri_ ] :> Replace[ uriExpression @ uri, HoldComplete[ expr_ ] :> (uri :> expr) ] ]
            ],
            {
                HoldComplete[ folded_foldedCode ] :> foldedCodeBoxes @ folded,
                _ :> refuse[ "`1` has an <Iconize> tag with content that is not valid code: `2`", quoted @ content ]
            }
        ]
    ];

iconizedBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing Tags*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*iconizeTag*)
iconizeTag // beginDefinition;

iconizeTag[ box: InterpretationBox[ DynamicModuleBox[ _, TemplateBox[ { _, name_, ___ }, ___ ], ___ ], expr_, ___ ] ] :=
    With[ { tag = iconizeTag[ name, iconizedText @ iconizedExpression @ HoldComplete @ expr ] },
        recordOriginal[ tag, box ];
        tag
    ];

(* Boxes without their interpretation: *)
iconizeTag[ TemplateBox[ { _, name_, ___ }, ___ ] ] := iconizeTag[ name, "\[Ellipsis]" ];

(* Only a name that was given is a label. Otherwise the name is made from the expression. *)
iconizeTag[ StyleBox[ name_, "IconizedCustomName", ___ ], content_String ] := StringJoin[
    "<Iconize label='",
    StringReplace[
        Block[ { $showStringCharacters = False }, boxToString @ name ],
        Append[ $xmlAttributeEscapes, "\"" -> "&quot;" ]
    ],
    "'>",
    content,
    "</Iconize>"
];

iconizeTag[ _, content_String ] := "<Iconize>" <> content <> "</Iconize>";

iconizeTag // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*iconizedExpression*)
iconizedExpression // beginDefinition;
(* Iconize with Method -> Compress (see inlineExpressionURI) holds compressed data: *)
iconizedExpression[ HoldComplete[ Uncompress[ string_String ] ] ] := Uncompress[ string, HoldComplete ];
iconizedExpression[ held_HoldComplete ] := held;
iconizedExpression // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*iconizedText*)
iconizedText // beginDefinition;

(* The code on one line, or a link with a preview of it if it is long. In an output cell the link has to fit in the
   limit for the cell with some space left, since the cell is cut there. *)
iconizedText[ held_HoldComplete ] :=
    With[ { text = If[ ByteCount @ held > $maxInputFormByteCount, None, heldCodeString @ held ] },
        If[ StringQ @ text && StringLength @ text <= Min[ $maxInlineLength, $inputFormTotalWidth / 2 ],
            escapeTagText @ longNames @ text,
            keepNotebookAttachment[ previewExpressionURI @ held, ByteCount @ held ]
        ]
    ];

iconizedText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*heldCodeString*)
heldCodeString // beginDefinition;

(* Held code as text on one line. The arguments of a Sequence are written without it. *)
heldCodeString[ HoldComplete[ Verbatim[ Sequence ][ args___ ] ], opts___ ] := heldCodeString[ HoldComplete @ args, opts ];

heldCodeString[ held_HoldComplete, opts___ ] := StringTrim @ StringReplace[
    ToString[ held, InputForm, opts, PageWidth -> Infinity, CharacterEncoding -> "Unicode" ],
    { StartOfString ~~ "HoldComplete[" -> "", "]" ~~ EndOfString -> "", "$CellContext`" -> "" }
];

heldCodeString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    $iconizeTagRule;
];

End[ ];
EndPackage[ ];
