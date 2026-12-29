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

(* Tests for the cell syntax of structured notebooks (see "Structured Notebooks" in docs/cell-syntax.md). The notebook
   tools with a definition notebook are tested in NotebookTools.wlt, and the notebook context in Context.wlt.
   Template input needs a front end, since it tokenizes the code. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    ClearAll[ snHeader, snCheckbox, snCheckboxes, snSections, snSection, snRead, snWrite, snCells, snBody, snFunction ];

    snHeader[ name_String, tag_String ] := Cell[ name, "Subsection", CellTags -> { tag, "TemplateCellGroup" }, Editable -> False ];

    snCheckbox[ value_, label_String, checked_ ] := TemplateBox[
        {
            CheckboxBox[ If[ checked, value, False ], { False, value } ],
            "\" \"",
            StyleBox[ ToString[ label, InputForm ], FontSize -> 12 ]
        },
        "RowDefault"
    ];

    snCheckboxes[ states_List ] := Cell[
        BoxData @ GridBox @ {
            { snCheckbox[ "Graphs & Networks", "Graphs & Networks", states[[ 1 ]] ], snCheckbox[ "Images", "Images", states[[ 2 ]] ] },
            { snCheckbox[ "MacOSX", "Mac", states[[ 3 ]] ] }
        },
        "Output",
        CellTags -> { "Categories", "CheckboxCell" },
        Editable -> False
    ];

    (* A small definition notebook of a function *)
    $snCells = {
        Cell[ "RotateWords", "Title", CellTags -> { "Title", "TemplateCell" } ],
        Cell[ "One-line description explaining the function\[CloseCurlyQuote]s basic purpose", "Text", CellTags -> { "Description", "TemplateCell" } ],
        snHeader[ "Definition", "Definition" ],
        Cell[ BoxData[ "x" ], "Input" ],
        snHeader[ "Keywords", "Keywords" ],
        Cell[ "a review comment", "ReviewerComment", CellTags -> { "ReviewerComment", "CommentCell" } ],
        Cell[ "torsion", "Item", CellTags -> "one" ],
        Cell[ "Smith normal form", "Item" ],
        Cell[ "homology", "Item" ],
        snHeader[ "Categories", "Categories" ],
        snCheckboxes @ { False, True, False },
        snHeader[ "Related Symbols", "Related Symbols" ],
        Cell[ BoxData[ "RotateLeft" ], "RelatedSymbol", FontFamily -> "Source Sans Pro" ],
        snHeader[ "Source/Reference Citation", "Source/Reference Citation" ],
        Cell[ TextData @ { "M. Cook, ", StyleBox[ "Complex Systems", FontSlant -> "Italic" ], ", 2004." }, "Text" ],
        snHeader[ "Links", "Links" ],
        Cell[ "Link to other related material", "Item" ]
    };

    (* Evaluates with the syntax of a function's definition notebook *)
    snFunction // Attributes = { HoldFirst };
    snFunction[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Common`$structuredNotebook = Wolfram`Chatbook`Common`structuredNotebook[ "Function" ],
            Wolfram`Chatbook`Common`$includeCellXML     = True,
            Wolfram`Chatbook`Common`$cellOriginals      = <| |>
        },
        eval
    ];

    snSections[ cells_List ] := Wolfram`Chatbook`Common`structuredSections @@ Transpose[ Wolfram`Chatbook`Common`cellStyleAndTags /@ cells ];

    (* The section with this id of the small notebook, with its cells *)
    snSection[ id_String ] := With[ { section = SelectFirst[ snSections @ $snCells, #[ "ID" ] === id & ] },
        <| section, "Cells" -> $snCells[[ section[ "Cells" ] ]], "Seen" -> True |>
    ];

    snRead[ section_Association ] := Wolfram`Chatbook`Common`sectionString[ section, section[ "Cells" ], False ];
    snRead[ id_String ] := snRead @ snSection @ id;

    (* The cells of a section after a block with this text is written, each with the position of the cell that it takes
       the place of, or the message of the refusal *)
    snWrite[ section_Association, text_String ] := Replace[
        Wolfram`Chatbook`Common`cellsFromString[
            "<cell id='" <> section[ "ID" ] <> "'>\n" <> text <> "\n</cell>",
            "Cells" -> <| section[ "ID" ] -> section |>
        ],
        {
            { KeyValuePattern[ "Cell" -> items_ ] } :> items,
            failure_Failure :> TemplateApply[ failure[ "MessageTemplate" ], failure[ "MessageParameters" ] ]
        }
    ];
    snWrite[ id_String, text_String ] := snWrite[ snSection @ id, text ];

    (* The contents of the cells of a section after a write *)
    snCells[ id_, text_String ] := Replace[ snWrite[ id, text ], items_List :> items[[ All, 2, 1 ]] ];

    (* A new cell of a style with this body, and the body of a cell *)
    snBody[ style_String, body_String ] := Replace[
        Wolfram`Chatbook`Common`cellsFromString[ "<cell style='" <> style <> "'>" <> body <> "</cell>" ],
        { KeyValuePattern[ "Cell" -> cell_ ] } :> cell
    ];
    snBody[ cell_Cell ] := StringReplace[
        CellToString[ cell, "IncludeXML" -> True, "PreserveBoxes" -> True ],
        StartOfString ~~ "<cell" ~~ Except[ ">" ]... ~~ ">\n" ~~ body___ ~~ "\n</cell>" ~~ EndOfString :> body
    ];,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Finding Sections*)
VerificationTest[
    snFunction @ Lookup[ snSections @ $snCells, { "ID", "Format", "Header", "Cells" } ],
    {
        { "Title"                  , "String"    , None, { 1 } },
        { "Description"            , "String"    , None, { 2 } },
        { "Keywords"               , "Strings"   , 5   , { 7, 8, 9 } }, (* the comment is not an item *)
        { "Categories"             , "Checkboxes", 10  , { 11 } },
        { "RelatedSymbols"         , "Strings"   , 12  , { 13 } },
        { "SourceReferenceCitation", "Markdown"  , 14  , { 15 } },
        { "Links"                  , "Links"     , 16  , { 17 } }
    },
    SameTest -> SameQ,
    TestID   -> "Sections"
]

(* The template that a new notebook is made from has all of the sections, and every text to replace in it is a placeholder *)
VerificationTest[
    $snTemplate = Cases[
        Get @ FileNameJoin @ {
            $InstallationDirectory, "SystemFiles", "Components", "FunctionResource", "Kernel", "Templates", "FunctionResourceDefinition.nb"
        } //. (slot_Symbol /; SymbolName @ Unevaluated @ slot === "TemplateSlot")[ ___, DefaultValue -> value_, ___ ] :> RuleCondition @ value,
        Cell[ Except[ _CellGroupData ], ___ ],
        Infinity
    ];
    UsingFrontEnd @ snFunction @ Module[ { sections, others },
        sections = snSections @ $snTemplate;
        others   = Delete[ $snTemplate, List /@ Flatten @ sections[[ All, "Cells" ]] ];
        {
            Complement[ Keys @ Wolfram`Chatbook`Common`$structuredNotebook[ "Sections" ], sections[[ All, "ID" ]] ],
            Cases[
                sections,
                section: KeyValuePattern[ "Format" -> Except[ "Checkboxes" ] ] :> section[ "ID" ] /;
                    StringFreeQ[ Wolfram`Chatbook`Common`sectionString[ section, $snTemplate[[ section[ "Cells" ] ]], False ], "placeholder='true'" ]
            ],
            Select[
                CellToString[ #, "IncludeXML" -> True, "PreserveBoxes" -> True ] & /@
                    Cases[ others, Cell[ _, "Input" | "Notes" | "Text" | "UsageDescription" | "UsageInputs", ___, CellTags -> tags_, ___ ] /; ! FreeQ[ tags, "DefaultContent" ] ],
                StringFreeQ[ "placeholder='true'" ]
            ]
        }
    ],
    { { }, { "WolframLanguageVersion" }, { } },
    SameTest -> SameQ,
    TestID   -> "Sections-Template"
]

(* A notebook of any other type has none *)
VerificationTest[
    {
        snSections @ $snCells,
        Wolfram`Chatbook`Common`structuredNotebook /@ { "Data", Missing[ "NotAvailable" ] }
    },
    { { }, { None, None } },
    SameTest -> SameQ,
    TestID   -> "Sections-OtherNotebook"
]

(* Older notebooks have the categories as items. A section that the notebook has twice is a block the first time. *)
VerificationTest[
    snFunction @ Lookup[
        snSections @ {
            snHeader[ "Categories", "Categories" ], Cell[ "Images", "Item" ],
            snHeader[ "Keywords", "Keywords" ], snHeader[ "Keywords", "Keywords" ], Cell[ "a", "Item" ]
        },
        { "ID", "Format", "Cells" }
    ],
    { { "Categories", "Strings", { 2 } }, { "Keywords", "Strings", { } } },
    SameTest -> SameQ,
    TestID   -> "Sections-OlderNotebook"
]

(* The toolbar marks a cell as a comment or as excluded with a second style. Such a cell is no item. *)
VerificationTest[
    snFunction @ Lookup[
        snSections @ {
            snHeader[ "Keywords", "Keywords" ],
            Cell[ "torsion", "Item" ],
            Cell[ "too broad?", "Item", "AuthorComment", CellTags -> { "AuthorComment", "CommentCell" } ],
            Cell[ "homology", "Item", "Excluded" ]
        },
        "Cells"
    ],
    { { 2 } },
    SameTest -> SameQ,
    TestID   -> "Sections-MarkedCells"
]

(* Each section is one element, in the place of its header *)
VerificationTest[
    snFunction @ Wolfram`Chatbook`Common`joinSections[ Range[ 17 ], snSections @ $snCells, { #1[ "ID" ], #2, #3 } & ],
    {
        { "Title", None, { 1 } }, { "Description", None, { 2 } }, 3, 4, { "Keywords", 5, { 7, 8, 9 } }, 6, { "Categories", 10, { 11 } },
        { "RelatedSymbols", 12, { 13 } }, { "SourceReferenceCitation", 14, { 15 } }, { "Links", 16, { 17 } }
    },
    SameTest -> SameQ,
    TestID   -> "JoinSections"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Blocks*)
VerificationTest[
    snFunction[ snRead /@ { "Title", "Description", "Keywords", "Categories", "RelatedSymbols", "SourceReferenceCitation" } ],
    {
        "<cell id='Title' format='String'>\nRotateWords\n</cell>",
        "<cell id='Description' format='String' placeholder='true'>\nOne-line description explaining the function\[CloseCurlyQuote]s basic purpose\n</cell>",
        "<cell id='Keywords' format='Strings'>\ntorsion\nSmith normal form\nhomology\n</cell>",
        "<cell id='Categories' format='Checkboxes'>\n[ ] Graphs & Networks\n[x] Images\n[ ] Mac\n</cell>",
        "<cell id='RelatedSymbols' format='Strings'>\nRotateLeft\n</cell>",
        "<cell id='SourceReferenceCitation' format='Markdown'>\nM. Cook, *Complex Systems*, 2004.\n</cell>"
    },
    SameTest -> SameQ,
    TestID   -> "SectionString"
]

VerificationTest[
    snFunction[ Wolfram`Chatbook`Common`sectionSummary[ #, #[ "Cells" ] ] & @ snSection @ # & /@ { "Keywords", "Categories", "Links" } ],
    { "torsion | Smith normal form | homology", "checked: Images", "(placeholder) Link to other related material" },
    SameTest -> SameQ,
    TestID   -> "SectionSummary"
]

(* A long list of checkboxes only shows the checked ones, unless all of it is asked for *)
VerificationTest[
    snFunction @ Block[ { Wolfram`Chatbook`Serialization`Private`$maxCheckboxes = 2 },
        {
            snRead[ "Categories" ],
            With[ { section = snSection[ "Categories" ] }, Wolfram`Chatbook`Common`sectionString[ section, section[ "Cells" ], True ] ]
        }
    ],
    {
        "<cell id='Categories' format='Checkboxes' truncated='true'>\n[x] Images\n(The other boxes are not checked. ReadCells with full: true shows them.)\n</cell>",
        "<cell id='Categories' format='Checkboxes'>\n[ ] Graphs & Networks\n[x] Images\n[ ] Mac\n</cell>"
    },
    SameTest -> SameQ,
    TestID   -> "SectionString-ManyCheckboxes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing Blocks*)

(* Whole lists and only changes. A line that stays keeps its cell, with its tag. *)
VerificationTest[
    snFunction @ {
        snCells[ "Keywords", "torsion\nSmith normal form\nhomology" ],
        snCells[ "Keywords", "torsion\nboundary\nhomology\ncycles" ],
        snCells[ "Keywords", "+ cycles\n- Smith normal form" ],
        snCells[ "Keywords", "torsion\n+ cycles" ], (* after that line *)
        snCells[ "Keywords", "- torsion\n- Smith normal form\n- homology" ],
        snWrite[ "Keywords", "- Smith normal form\n+ cycles" ]
    },
    {
        { "torsion", "Smith normal form", "homology" },
        { "torsion", "boundary", "homology", "cycles" },
        { "torsion", "homology", "cycles" },
        { "torsion", "cycles", "Smith normal form", "homology" },
        { },
        { { 1, Cell[ "torsion", "Item", CellTags -> "one" ] }, { 2, Cell[ "cycles", "Item" ] }, { 3, Cell[ "homology", "Item" ] } }
    },
    SameTest -> SameQ,
    TestID   -> "WriteStrings"
]

(* What models write around the lines *)
VerificationTest[
    snFunction @ {
        snCells[ "Keywords", "* torsion\n\[Bullet] a & b\n&lt;c&gt;" ],
        snCells[ "RelatedSymbols", "``RotateLeft``\n[RotateRight](paclet:ref/RotateRight)" ],
        snCells[ "RelatedSymbols", "- ``RotateLeft``\n+``RotateRight``" ], (* also without a space after the sign *)
        snCells[ "Links", "- [a](https://a.b)" ], (* a bullet: there is nothing to remove from a placeholder *)
        snCells[ "Title", "``RotateWords2``" ],
        snCells[ "Description", "Rotate the words\nof a string" ]
    },
    {
        { "torsion", "a & b", "<c>" },
        { BoxData[ "RotateLeft" ], BoxData[ "RotateRight" ] },
        { BoxData[ "RotateRight" ] },
        { TextData @ ButtonBox[ "a", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://a.b" ], None }, ButtonNote -> "https://a.b" ] },
        { "RotateWords2" },
        { "Rotate the words of a string" }
    },
    SameTest -> SameQ,
    TestID   -> "WriteStrings-Forms"
]

(* The user deleted the text of the template, and the item is still there *)
VerificationTest[
    snFunction @ snCells[ <| snSection[ "Keywords" ], "Cells" -> { Cell[ "", "Item" ] }, "Seen" -> False |>, # ] & /@ { "+ torsion\n+ cycles", "- torsion\n- cycles" },
    { { "torsion", "cycles" }, { "torsion", "cycles" } },
    SameTest -> SameQ,
    TestID   -> "WriteStrings-EmptiedItem"
]

VerificationTest[
    snFunction @ {
        snCells[ "Links", "https://a.b/c_d" ],
        snCells[ "SourceReferenceCitation", "M. Cook, *Complex Systems*, 2004.\nSee [this](https://a.b)." ]
    },
    {
        { TextData @ ButtonBox[ "https://a.b/c_d", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://a.b/c_d" ], None }, ButtonNote -> "https://a.b/c_d" ] },
        {
            TextData @ { "M. Cook, ", StyleBox[ "Complex Systems", FontSlant -> "Italic" ], ", 2004." },
            TextData @ { "See ", ButtonBox[ "this", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://a.b" ], None }, ButtonNote -> "https://a.b" ], "." }
        }
    },
    SameTest -> SameQ,
    TestID   -> "WriteLinksAndCitations"
]

VerificationTest[
    snFunction @ {
        snWrite[ "Keywords", "- torsion\n- cycles" ],
        snWrite[ KeyDrop[ snSection[ "Keywords" ], "Seen" ], "cycles" ],
        snWrite[ "Title", "- RotateWords" ],
        snWrite[ "Links", "a page" ],
        snWrite[ "SourceReferenceCitation", "see ``Range``" ],
        snWrite[ "Categories", "[x] Trees" ],
        snWrite[ "Categories", "Images" ]
    },
    {
        _? (StringMatchQ[ "Cell Keywords has no line \"cycles\". *Its lines are: torsion | Smith normal form | homology." ]),
        _? (StringContainsQ[ "Keywords has not been shown in this chat" ]),
        _? (StringContainsQ[ "Title can't be empty" ]),
        _? (StringContainsQ[ "Links has a line that is not one web link: \"a page\"" ]),
        _? (StringContainsQ[ "SourceReferenceCitation has code, math or a documentation link" ]),
        _? (StringContainsQ[ "Categories has no checkbox \"Trees\". Its boxes are: Graphs & Networks | Images | Mac." ]),
        _? (StringContainsQ[ "Categories has a line without a checkbox: \"Images\"" ])
    },
    SameTest -> MatchQ,
    TestID   -> "WriteBlocks-Refused"
]

(* Only the boxes that a line names change, by their labels or values, and nothing else of the locked cell does *)
VerificationTest[
    snFunction @ Map[
        snWrite[ "Categories", # ] &,
        {
            "[x] Graphs & Networks\n[ ] images",
            "- [ ] Images\n+ [x] MacOSX",
            "- [x] Images\n+ [ ] Images", (* a diff *)
            "+ Mac\n- Images",
            "[\[Checkmark]] mac"
        }
    ],
    { { 1, snCheckboxes @ # } } & /@ {
        { True, False, False },
        { False, False, True },
        { False, False, False },
        { False, False, True },
        { False, True, True }
    },
    SameTest -> SameQ,
    TestID   -> "WriteCheckboxes"
]

(* A cell that shows a change has the cell from before it in an option *)
VerificationTest[
    snFunction @ With[
        {
            section = <|
                snSection[ "Categories" ],
                "Cells" -> { Append[ snCheckboxes @ { False, True, False }, CellDiff -> snCheckboxes @ { True, False, False } ] }
            |>
        },
        { snRead @ section, snWrite[ section, "[x] Mac" ] }
    ],
    {
        "<cell id='Categories' format='Checkboxes'>\n[ ] Graphs & Networks\n[x] Images\n[ ] Mac\n</cell>",
        { { 1, Append[ snCheckboxes @ { False, True, True }, CellDiff -> snCheckboxes @ { True, False, False } ] } }
    },
    SameTest -> SameQ,
    TestID   -> "WriteCheckboxes-ShownChange"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cell Tags*)

(* The options and tags of the template are not shown *)
VerificationTest[
    snFunction[
        CellToString[ #, "IncludeXML" -> True ] & /@ {
            Cell[
                TextData @ { "Usage", Cell[ BoxData @ TemplateBox[ { "help" }, "MoreInfoOpenerButtonTemplate" ] ] },
                "Subsection",
                CellTags -> { "TemplateCellGroup", "Usage" },
                Editable -> False,
                DefaultNewCellStyle -> "Text"
            ],
            Cell[ "a note", "Notes", FontFamily -> "Source Sans Pro", CellTags -> { "TabNext", "mine" }, TaggingRules -> { }, Background -> Red ],
            Cell[ "Additional information about usage and options.", "Notes", CellTags -> "DefaultContent" ]
        }
    ],
    {
        "<cell id='c1' style='Subsection'>\nUsage\n</cell>",
        "<cell id='c1' style='Notes' CellTags='mine' options='Background -> RGBColor[1, 0, 0]'>\na note\n</cell>",
        "<cell id='c1' style='Notes' placeholder='true'>\nAdditional information about usage and options.\n</cell>"
    },
    SameTest -> SameQ,
    TestID   -> "CellTags"
]

(* A new cell has a style. The attributes of a block are not dropped from it without a word. *)
VerificationTest[
    MatchQ[ snFunction @ Wolfram`Chatbook`Common`cellsFromString[ "<cell format='Strings'>Results</cell>" ], _Failure ],
    True,
    SameTest -> SameQ,
    TestID   -> "CellTags-FormatOfNewCell"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Template Input*)
VerificationTest[
    $snArgument = StyleBox[ "simplex", "TI" ];
    $snInline   = Cell[ BoxData @ #, "InlineFormula", FontFamily -> "Source Sans Pro" ] &;
    UsingFrontEnd @ snFunction @ {
        snBody[ "UsageInputs", "``Groups[{simplex$1, simplex$2, $$}]``" ],
        snBody[ "UsageInputs", "Groups[<|simplex|>]" ],
        snBody[ "UsageDescription", "gives the groups of ``simplex$1``." ],
        snBody[ "Notes", "It can be ``\"a prop, too\"`` or *simplex*." ],
        snBody[ "Text", "Use ``\"red\"`` and not !``\"simplex$1\"``, !`simplex$1` or !``Range[simplex, 1]``:" ]
    },
    {
        Cell[
            BoxData @ RowBox @ {
                "Groups", "[",
                RowBox @ {
                    "{",
                    RowBox @ {
                        SubscriptBox[ $snArgument, StyleBox[ "1", "TR" ] ], ",",
                        SubscriptBox[ $snArgument, StyleBox[ "2", "TR" ] ], ",",
                        StyleBox[ "\[Ellipsis]", "TR" ]
                    },
                    "}"
                },
                "]"
            },
            "UsageInputs",
            FontFamily -> "Source Sans Pro"
        ],
        Cell[
            BoxData @ RowBox @ { "Groups", "[", RowBox @ { "<|", $snArgument, "|>" }, "]" },
            "UsageInputs",
            FontFamily -> "Source Sans Pro"
        ],
        Cell[ TextData @ { "gives the groups of ", $snInline @ SubscriptBox[ $snArgument, StyleBox[ "1", "TR" ] ], "." }, "UsageDescription" ],
        Cell[
            TextData @ { "It can be ", $snInline[ "\"\!\(\*StyleBox[\"a prop, too\", \"TI\"]\)\"" ], " or ", $snInline @ $snArgument, "." },
            "Notes"
        ],
        Cell[
            TextData @ {
                "Use ", $snInline[ "\"\!\(\*StyleBox[\"red\", \"TI\"]\)\"" ],
                " and not ", $snInline[ "\"simplex$1\"" ],
                ", ", $snInline[ "simplex$1" ],
                " or ", $snInline @ RowBox @ { "Range", "[", RowBox @ { "simplex", ",", "1" }, "]" }, ":"
            },
            "Text"
        ]
    },
    SameTest -> SameQ,
    TestID   -> "TemplateInput"
]

(* A "!" that is text can be written as an entity, and neither white space nor a string that could not be read back is formatted *)
VerificationTest[
    UsingFrontEnd @ snFunction[ snBody[ "Text", # ][[ 1, 1 ]] & /@ { "Not &#33;``n``.", "A `` ``.", "A ``\"a\\nb\"``." } ],
    {
        { "Not !", $snInline @ StyleBox[ "n", "TI" ], "." },
        { "A ", $snInline[ " " ], "." },
        { "A ", $snInline[ "\"a\\nb\"" ], "." }
    },
    SameTest -> SameQ,
    TestID   -> "TemplateInput-AsItIs"
]

(* The link of a symbol is a cell of its own, however it is written, and so is any other link to the documentation: the
   links of one cell are all highlighted when the mouse is over any of them *)
VerificationTest[
    UsingFrontEnd @ snFunction @ {
        SameQ @@ (snBody[ "Notes", # ] & /@ { "A ``Point``.", "A [Point](paclet:ref/Point).", "A [``Point``](paclet:ref/Point)." }),
        snBody[ "Notes", "A ``Point``." ][[ 1, 1, 2 ]],
        snBody[ "Notes", "See [the guide](paclet:guide/Graphs)." ][[ 1, 1, 2 ]],
        snBody[ "Notes", "``RotateWords`` is not a System symbol." ][[ 1, 1, 1 ]]
    },
    {
        True,
        Cell[
            BoxData @ TagBox[ ButtonBox[ StyleBox[ "Point", "SymbolsRefLink", ___ ], ___, ButtonData -> "paclet:ref/Point", ___ ], _ ],
            "InlineFormula",
            FontFamily -> "Source Sans Pro"
        ],
        Cell @ TextData @ ButtonBox[ "the guide", BaseStyle -> "Link", ButtonData -> "paclet:guide/Graphs" ],
        Cell[ BoxData[ "RotateWords" ], "InlineFormula", FontFamily -> "Source Sans Pro" ]
    },
    SameTest -> MatchQ,
    TestID   -> "TemplateInput-Links"
]

(* A cell is read as the text that writes it *)
VerificationTest[
    UsingFrontEnd @ snFunction[
        Function[ { style, body }, snBody @ snBody[ style, body ] ] @@@ {
            { "UsageInputs"     , "``Groups[{simplex$1, simplex$2, $$}]``" },
            { "UsageDescription", "gives ``n`` groups of ``{simplex$1, simplex$2}`` for ``Range``." },
            { "Notes"           , "It can be ``\"prop\"`` or [the guide](paclet:guide/Graphs)." },
            { "Text"            , "Not !``simplex$1``, !``\"prop\"`` or !``Range``, but ``1 + 2``. Hello!``simplex``, !``Range````n``" },
            { "TableNotes"      , "\n| ``Method`` | ``Automatic`` | the method to use |\n| ``\"prop\"`` | 1 | a \\| b |\n" }
        }
    ],
    {
        "``Groups[{simplex$1, simplex$2, $$}]``",
        "gives ``n`` groups of ``{simplex$1, simplex$2}`` for ``Range``.",
        "It can be ``\"prop\"`` or [the guide](paclet:guide/Graphs).",
        "Not !``simplex$1``, !``\"prop\"`` or !``Range``, but ``1 + 2``. Hello!``simplex``, !``Range````n``",
        "| ``Method`` | ``Automatic`` | the method to use |\n| ``\"prop\"`` | 1 | a \\| b |"
    },
    SameTest -> SameQ,
    TestID   -> "TemplateInput-ReadBack"
]

(* The header of a table is left out, since there is no place for it, and an entry before the first bar can be an icon *)
VerificationTest[
    UsingFrontEnd @ snFunction @ Replace[
        snBody[ "TableNotes", "\n| Option | Text |\n| --- | --- |\n| | a |\n| ``x`` | b |\n" ],
        Cell[ BoxData @ GridBox @ rows_, "TableNotes" ] :> rows
    ],
    {
        { Cell[ _String, "TableRowIcon" ], Cell[ "a", "TableText" ] },
        { Cell[ TextData @ { Cell[ BoxData @ StyleBox[ "x", "TI" ], "InlineFormula", _ ] }, "TableText" ], Cell[ "b", "TableText" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "TableNotes"
]

(* A bar in inline code can be escaped as in Markdown, and a long run of dashes in an entry is text *)
VerificationTest[
    UsingFrontEnd @ snFunction @ Replace[
        snBody[ "TableNotes", "\n| " <> StringRepeat[ "-", 60 ] <> " x | ``\"A\" \\| \"B\"`` |\n" ],
        Cell[ BoxData @ GridBox @ rows_, "TableNotes" ] :> rows
    ],
    { { Cell[ _, "TableText" ], Cell[ TextData @ { Cell[ BoxData @ RowBox @ { "\"A\"", "|", "\"B\"" }, "InlineFormula", _ ] }, "TableText" ] } },
    SameTest -> MatchQ,
    TestID   -> "TableNotes-BarsAndDashes"
]

(* Code cells and other notebooks have no template input *)
VerificationTest[
    UsingFrontEnd @ {
        snFunction @ snBody[ "Input", "\nRange[x]\n" ],
        snBody[ "Notes", "A ``Range[x]``." ],
        snBody[ "Notes", "Not !``x``." ]
    },
    {
        Cell[ BoxData @ RowBox @ { "Range", "[", "x", "]" }, "Input" ],
        Cell[ TextData @ { "A ", Cell[ BoxData[ "Range[x]" ], "InlineCode" ], "." }, "Notes" ],
        Cell[ TextData @ { "Not !", Cell[ BoxData[ "x" ], "InlineCode" ], "." }, "Notes" ]
    },
    SameTest -> SameQ,
    TestID   -> "TemplateInput-OnlyInText"
]

(* A comment for the reviewer gets what the toolbar gives it *)
VerificationTest[
    snFunction @ snBody[ "AuthorComment", "Done." ],
    Cell[ "Done.", "AuthorComment", CellTags -> { "AuthorComment", "CommentCell" }, CellFrameLabels -> { { None, _Cell }, { None, None } } ],
    SameTest -> MatchQ,
    TestID   -> "AuthorComment"
]

(* :!CodeAnalysis::EndBlock:: *)
