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

VerificationTest[
    Context @ $DefaultSkills,
    "Wolfram`Chatbook`",
    SameTest -> MatchQ,
    TestID   -> "DefaultSkillsContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Test Definitions*)
VerificationTest[
    writeTestFile // ClearAll;

    writeTestFile[ file_String, bytes_ByteArray ] := (
        Quiet @ CreateDirectory[ DirectoryName @ file, CreateIntermediateDirectories -> True ];
        WithCleanup[ stream = OpenWrite[ file, BinaryFormat -> True ], BinaryWrite[ stream, bytes ], Close @ stream ];
        file
    );

    writeTestFile[ file_String, text_String ] := writeTestFile[ file, StringToByteArray[ text, "UTF-8" ] ];

    $tempRoot = CreateDirectory[ ];

    (* A skill using CRLF line endings, a byte order mark, and a multi-line description: *)
    $sampleSkillDir = FileNameJoin @ { $tempRoot, "sample-skill" };
    writeTestFile[
        FileNameJoin @ { $sampleSkillDir, "SKILL.md" },
        StringJoin[
            "\:feff---\r\n",
            "name: sample-skill\r\n",
            "description: >\r\n",
            "  A sample skill\r\n",
            "  for testing.\r\n",
            "license: MIT\r\n",
            "---\r\n",
            "\r\n",
            "# Sample Skill\r\n",
            "\r\n",
            "Read references/guide.md for details.\r\n"
        ]
    ];

    writeTestFile[ FileNameJoin @ { $sampleSkillDir, "references", "guide.md" }, "# Guide\n\nThe guide code is 12345.\n" ];
    writeTestFile[ FileNameJoin @ { $sampleSkillDir, "scripts", "run.wl" }, "Print[ \"hello\" ]\n" ];
    writeTestFile[ FileNameJoin @ { $sampleSkillDir, "data.bin" }, ByteArray @ { 0, 1, 2, 3, 0, 255 } ];
    writeTestFile[ FileNameJoin @ { $sampleSkillDir, ".env" }, "SECRET=1\n" ];
    writeTestFile[ FileNameJoin @ { $sampleSkillDir, ".hidden", "secret.txt" }, "secret\n" ];
    writeTestFile[ FileNameJoin @ { $sampleSkillDir, "__pycache__", "cached.pyc" }, "cached\n" ];

    (* A skill without a name in its frontmatter: *)
    $unnamedSkillDir = FileNameJoin @ { $tempRoot, "unnamed-skill" };
    writeTestFile[ FileNameJoin @ { $unnamedSkillDir, "SKILL.md" }, "---\ndescription: No name here.\n---\nBody\n" ];

    (* A skill without a description: *)
    $noDescriptionSkillDir = FileNameJoin @ { $tempRoot, "no-description" };
    writeTestFile[ FileNameJoin @ { $noDescriptionSkillDir, "SKILL.md" }, "---\nname: no-description\n---\nBody\n" ];

    DirectoryQ @ $sampleSkillDir,
    True,
    SameTest -> SameQ,
    TestID   -> "TestDefinitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Built-in Skills*)
VerificationTest[
    $builtInSkillsDirectory = Wolfram`Chatbook`Skills`Private`$builtInSkillsDirectory,
    _String? DirectoryQ,
    SameTest -> MatchQ,
    TestID   -> "BuiltInSkills-Directory"
]

VerificationTest[
    AssociationQ @ $DefaultSkills && AllTrue[ $DefaultSkills, MatchQ @ HoldPattern @ LLMSkill[ _Association, ___ ] ],
    True,
    SameTest -> SameQ,
    TestID   -> "BuiltInSkills-DefaultSkills"
]

(* Every skill directory in AgentTools/AgentSkills should load successfully: *)
VerificationTest[
    Sort @ Keys @ $DefaultSkills,
    Sort[ FileNameTake /@ FileNames[ All, $builtInSkillsDirectory ] ],
    SameTest -> SameQ,
    TestID   -> "BuiltInSkills-AllSkillsLoad"
]

(* The "AgentTools" paclet extension offers the skills to other AI apps. It can only declare skills that exist, and has to
   use the default root, which is the directory that Chatbook reads: *)
VerificationTest[
    Cases[
        PacletObject[ "Wolfram/Chatbook" ][ "Extensions" ],
        { "AgentTools", "AgentSkills" -> skills_List } :> Complement[ skills, Keys @ $DefaultSkills ]
    ],
    { { } },
    SameTest -> SameQ,
    TestID   -> "BuiltInSkills-AgentToolsExtension"
]

VerificationTest[
    $builtInSkill = $DefaultSkills[ "resource-function-authoring" ],
    HoldPattern @ LLMSkill[
        KeyValuePattern @ {
            "Name"        -> "resource-function-authoring",
            "Description" -> _String? (StringContainsQ[ "Wolfram Function Repository" ]),
            "Location"    -> File[ _String? DirectoryQ ],
            "Body"        -> _String? (StringStartsQ[ "# " ])
        },
        ___
    ],
    SameTest -> MatchQ,
    TestID   -> "BuiltInSkills-ResourceFunctionAuthoring"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`skillDirectory @ $builtInSkill,
    FileNameJoin @ { $builtInSkillsDirectory, "resource-function-authoring" },
    SameTest -> SameQ,
    TestID   -> "BuiltInSkills-ResourceFunctionAuthoring-Directory"
]

(* Built-in skills are selected by directory name before they are imported, so names must match directory names: *)
VerificationTest[
    Select[
        FileNames[ "SKILL.md", $builtInSkillsDirectory, { 2 } ],
        Function[
            file,
            Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[
                Wolfram`Chatbook`Skills`Private`readSkillText @ file
            ][ "Frontmatter", "name" ] =!= FileNameTake[ file, { -2 } ]
        ]
    ],
    { },
    SameTest -> SameQ,
    TestID   -> "BuiltInSkills-NamesMatchDirectories"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Parsing*)
VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[
        "---\nname: my-skill\ndescription: Does things.\n---\n\n# Body\n\nText\n"
    ],
    <|
        "Frontmatter" -> <| "name" -> "my-skill", "description" -> "Does things." |>,
        "Body"        -> "# Body\n\nText"
    |>,
    SameTest -> SameQ,
    TestID   -> "ParseSkillMarkdown-Basic"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[
        "\:feff---\r\nname: my-skill\r\ndescription: Does things.\r\n---\r\nLine 1\r\nLine 2\r\n"
    ],
    <|
        "Frontmatter" -> <| "name" -> "my-skill", "description" -> "Does things." |>,
        "Body"        -> "Line 1\nLine 2"
    |>,
    SameTest -> SameQ,
    TestID   -> "ParseSkillMarkdown-LineEndings"
]

(* Unquoted colons in values are invalid YAML, but are common in skills written for other clients: *)
VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[
        "---\nname: pdf-skill\ndescription: Use this skill when: the user asks about PDFs\n---\nBody"
    ][ "Frontmatter" ],
    <| "name" -> "pdf-skill", "description" -> "Use this skill when: the user asks about PDFs" |>,
    SameTest -> SameQ,
    TestID   -> "ParseSkillMarkdown-UnquotedColon"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[
        "---\nname: my-skill\ndescription: \"Quoted: with a colon\"\nallowed-tools: Bash(git:*) Read\n---\n"
    ],
    <|
        "Frontmatter" -> <|
            "name"          -> "my-skill",
            "description"   -> "Quoted: with a colon",
            "allowed-tools" -> "Bash(git:*) Read"
        |>,
        "Body" -> ""
    |>,
    SameTest -> SameQ,
    TestID   -> "ParseSkillMarkdown-QuotedColon"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[ "# No frontmatter\n\nJust markdown." ],
    Failure[ "InvalidSkill", KeyValuePattern[ "MessageParameters" -> { _String? (StringContainsQ[ "---" ]) } ] ],
    SameTest -> MatchQ,
    TestID   -> "ParseSkillMarkdown-MissingFrontmatter"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[ "---\nname: my-skill\ndescription: Unclosed.\n" ],
    Failure[ "InvalidSkill", _ ],
    SameTest -> MatchQ,
    TestID   -> "ParseSkillMarkdown-UnclosedFrontmatter"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`parseSkillMarkdown[ "---\nname: [unclosed\n---\nBody", "SKILL.md" ],
    Failure[ "InvalidSkill", KeyValuePattern[ "MessageParameters" -> { "SKILL.md", _String } ] ],
    SameTest -> MatchQ,
    TestID   -> "ParseSkillMarkdown-InvalidYAML"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Loading Skills*)
VerificationTest[
    $sampleSkill = Wolfram`Chatbook`Skills`Private`importSkill @ $sampleSkillDir,
    HoldPattern @ LLMSkill[
        KeyValuePattern @ {
            "Name"        -> "sample-skill",
            "Description" -> "A sample skill for testing.",
            "Location"    -> File[ dir_ /; dir === $sampleSkillDir ],
            "Body"        -> "# Sample Skill\n\nRead references/guide.md for details.",
            "License"     -> "MIT"
        },
        ___
    ],
    SameTest -> MatchQ,
    TestID   -> "ImportSkill-Directory"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`importSkill @ File @ FileNameJoin @ { $sampleSkillDir, "SKILL.md" },
    $sampleSkill,
    SameTest -> SameQ,
    TestID   -> "ImportSkill-File"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`importSkill @ $unnamedSkillDir,
    HoldPattern @ LLMSkill[ KeyValuePattern[ "Name" -> "unnamed-skill" ], ___ ],
    SameTest -> MatchQ,
    TestID   -> "ImportSkill-NameFromDirectory"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`makeSkill[
        <| "name" -> "", "description" -> "An empty name." |>,
        "Body",
        FileNameJoin @ { $unnamedSkillDir, "SKILL.md" }
    ],
    HoldPattern @ LLMSkill[ KeyValuePattern[ "Name" -> "unnamed-skill" ], ___ ],
    SameTest -> MatchQ,
    TestID   -> "ImportSkill-EmptyName"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`importSkill @ $noDescriptionSkillDir,
    Failure[ "InvalidSkill", KeyValuePattern[ "MessageParameters" -> { _, _String? (StringContainsQ[ "description" ]) } ] ],
    SameTest -> MatchQ,
    TestID   -> "ImportSkill-MissingDescription"
]

VerificationTest[
    Wolfram`Chatbook`Skills`Private`importSkill @ FileNameJoin @ { $tempRoot, "does-not-exist" },
    Failure[ "MissingSkillFile", _ ],
    SameTest -> MatchQ,
    TestID   -> "ImportSkill-MissingFile"
]

(* Parsed skills are cached until the file is modified: *)
VerificationTest[
    Module[ { file, before, after },
        file = FileNameJoin @ { $unnamedSkillDir, "SKILL.md" };
        before = Wolfram`Chatbook`Skills`Private`importSkill @ $unnamedSkillDir;
        writeTestFile[ file, "---\ndescription: Updated.\n---\nNew body\n" ];
        SetFileDate[ file, DateObject[ { 2020, 1, 1, 0, 0, 0 } ], "Modification" ];
        after = Wolfram`Chatbook`Skills`Private`importSkill @ $unnamedSkillDir;
        Wolfram`Chatbook`Skills`Private`skillDescription /@ { before, after }
    ],
    { "No name here.", "Updated." },
    SameTest -> SameQ,
    TestID   -> "ImportSkill-CacheInvalidation"
]

(* Hidden files and ignored directories are not listed: *)
VerificationTest[
    Wolfram`Chatbook`Skills`Private`skillResourceFiles @ $sampleSkillDir,
    { "data.bin", "references/guide.md", "scripts/run.wl" },
    SameTest -> SameQ,
    TestID   -> "SkillResourceFiles"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Resolving Skills*)
(* Notebook editing is on in these tests, since the resource-function-authoring skill can need it (Notebook Editing): *)
VerificationTest[
    resolvedSkillNames // ClearAll;
    resolvedSkillNames[ spec_ ] := resolvedSkillNames[ spec, True ];
    resolvedSkillNames[ spec_, toolsEnabled_ ] :=
        Wolfram`Chatbook`Skills`Private`skillName /@ Wolfram`Chatbook`Common`resolveSkills[
            <| "ToolsEnabled" -> toolsEnabled, "NotebookEditing" -> True, "Skills" -> spec |>
        ][ "Skills" ];
    resolvedSkillNames[ Automatic ],
    { },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-Automatic-SkipsOptIn"
]

VerificationTest[
    MemberQ[ resolvedSkillNames[ All ], "resource-function-authoring" ],
    True,
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-All"
]

VerificationTest[
    resolvedSkillNames /@ { None, { }, "resource-function-authoring", { "resource-function-authoring" } },
    { { }, { }, { "resource-function-authoring" }, { "resource-function-authoring" } },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-Names"
]

VerificationTest[
    resolvedSkillNames @ { "resource-function-authoring", $sampleSkill, "resource-function-authoring" },
    { "resource-function-authoring", "sample-skill" },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-LLMSkillObjects"
]

(* ParentList inherits the default skills: *)
VerificationTest[
    resolvedSkillNames @ { $sampleSkill, ParentList },
    { "sample-skill" },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-ParentList"
]

VerificationTest[
    resolvedSkillNames @ { "does-not-exist", "resource-function-authoring" },
    { "resource-function-authoring" },
    { Chatbook::SkillNotFound },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-NotFound"
]

VerificationTest[
    resolvedSkillNames @ { 123 },
    { },
    { Chatbook::InvalidSkillSpecification },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-InvalidSpecification"
]

(* LLMSkill expressions that were not validated by LLMFunctions need a name and a body: *)
VerificationTest[
    resolvedSkillNames @ { System`Private`ConstructNoEntry[ LLMSkill, <| "Name" -> "no-body" |> ] },
    { },
    { Chatbook::InvalidSkillSpecification },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-InvalidSkillObject"
]

(* Skills can only be activated with a tool call: *)
VerificationTest[
    resolvedSkillNames[ All, False ],
    { },
    SameTest -> SameQ,
    TestID   -> "ResolveSkills-ToolsDisabled"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Lazy Built-in Skills*)
(* Importing a skill is slow (the first YAML import loads the importer), so built-in skills are only imported when the
   specification can use them: *)
VerificationTest[
    importedBuiltInSkills // ClearAll;

    (* Gives the names of the resolved skills and the directory names of the skill files that were imported: *)
    importedBuiltInSkills[ spec_ ] := Module[ { imported = { } },
        Internal`InheritedBlock[ { Wolfram`Chatbook`Skills`Private`importSkill },
            PrependTo[
                DownValues @ Wolfram`Chatbook`Skills`Private`importSkill,
                HoldPattern @ Wolfram`Chatbook`Skills`Private`importSkill[ file_String ] :>
                    Null /; (AppendTo[ imported, FileNameTake[ file, { -2 } ] ]; False)
            ];
            {
                Wolfram`Chatbook`Skills`Private`skillName /@ Wolfram`Chatbook`Skills`Private`getSkills @ spec,
                imported
            }
        ]
    ];

    $automaticBuiltInSkills = DeleteCases[ Keys @ $DefaultSkills, Alternatives @@ Wolfram`Chatbook`Skills`Private`$optInSkills ];

    MemberQ[ Wolfram`Chatbook`Skills`Private`$optInSkills, "resource-function-authoring" ],
    True,
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-Definitions"
]

VerificationTest[
    importedBuiltInSkills /@ { Automatic, Inherited, ParentList },
    ConstantArray[ { $automaticBuiltInSkills, $automaticBuiltInSkills }, 3 ],
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-Automatic-SkipsOptIn"
]

VerificationTest[
    With[ { name = "resource-function-authoring" },
        importedBuiltInSkills /@ { name, { name }, { { name } }, { None, name } }
    ],
    (* None in a list turns off every skill, so nothing is imported for it: *)
    Append[ ConstantArray[ { { "resource-function-authoring" }, { "resource-function-authoring" } }, 3 ], { { }, { } } ],
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-Names"
]

VerificationTest[
    importedBuiltInSkills @ All,
    { Keys @ $DefaultSkills, Keys @ $DefaultSkills },
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-All"
]

(* Specifications that can't use built-in skills don't look for them: *)
VerificationTest[
    Module[ { touched = False },
        Block[ { Wolfram`Chatbook`Skills`Private`$builtInSkillsDirectory },
            Wolfram`Chatbook`Skills`Private`$builtInSkillsDirectory := (touched = True; $Failed);
            {
                Wolfram`Chatbook`Skills`Private`getSkills /@ { None, { }, { None }, { $sampleSkill } },
                touched
            }
        ]
    ],
    { { { }, { }, { }, { $sampleSkill } }, False },
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-None"
]

(* Resolving skills gives the same result as importing all built-in skills first: *)
VerificationTest[
    $fakeBuiltInSkillsDir = FileNameJoin @ { $tempRoot, "built-in" };
    Scan[
        writeTestFile[
            FileNameJoin @ { $fakeBuiltInSkillsDir, #, "SKILL.md" },
            "---\nname: " <> # <> "\ndescription: The " <> # <> " skill.\n---\nBody of " <> # <> "\n"
        ] &,
        { "alpha-skill", "beta-skill", "opt-in-skill" }
    ];
    writeTestFile[ FileNameJoin @ { $fakeBuiltInSkillsDir, "broken-skill", "SKILL.md" }, "---\nname: broken-skill\n---\n" ];

    Block[
        {
            Wolfram`Chatbook`Skills`Private`$builtInSkillsDirectory = $fakeBuiltInSkillsDir,
            Wolfram`Chatbook`Skills`Private`$optInSkills            = { "opt-in-skill" }
        },
        {
            Keys @ $DefaultSkills,
            Select[
                {
                    Automatic,
                    Inherited,
                    ParentList,
                    None,
                    All,
                    { },
                    "alpha-skill",
                    "opt-in-skill",
                    { "opt-in-skill", Automatic },
                    { Automatic, "opt-in-skill", "beta-skill" },
                    { $sampleSkill, ParentList },
                    { { "opt-in-skill" }, All },
                    { None, $sampleSkill }
                },
                Wolfram`Chatbook`Skills`Private`getSkills[ # ] =!=
                    Wolfram`Chatbook`Skills`Private`getSkills[ #, $DefaultSkills ] &
            ]
        }
    ],
    { { "alpha-skill", "beta-skill", "opt-in-skill" }, { } },
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-SameResult"
]

VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Skills`Private`$builtInSkillsDirectory = $fakeBuiltInSkillsDir,
            Wolfram`Chatbook`Skills`Private`$optInSkills            = { "opt-in-skill" }
        },
        importedBuiltInSkills /@ { Automatic, None, "opt-in-skill", { "beta-skill", "opt-in-skill" }, All }
    ],
    {
        { { "alpha-skill", "beta-skill" }, { "alpha-skill", "beta-skill", "broken-skill" } },
        { { }, { } },
        { { "opt-in-skill" }, { "opt-in-skill" } },
        { { "beta-skill", "opt-in-skill" }, { "beta-skill", "opt-in-skill" } },
        {
            { "alpha-skill", "beta-skill", "opt-in-skill" },
            { "alpha-skill", "beta-skill", "broken-skill", "opt-in-skill" }
        }
    },
    SameTest -> SameQ,
    TestID   -> "LazyBuiltInSkills-ImportedSkills"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Skill Tool*)
VerificationTest[
    $skillTool = Wolfram`Chatbook`Skills`Private`makeSkillTool @ { $builtInSkill, $sampleSkill },
    HoldPattern[ _LLMTool ],
    SameTest -> MatchQ,
    TestID   -> "SkillTool-Create"
]

VerificationTest[
    KeyTake[ $skillTool[ "Data" ], { "Name", "CanonicalName", "ShortName" } ],
    <| "Name" -> "activate_skill", "CanonicalName" -> "ActivateSkill", "ShortName" -> "skill" |>,
    SameTest -> SameQ,
    TestID   -> "SkillTool-Names"
]

VerificationTest[
    $skillTool[ "JSONSchema" ],
    KeyValuePattern @ {
        "properties" -> KeyValuePattern @ {
            "name" -> KeyValuePattern[ "enum" -> { "resource-function-authoring", "sample-skill" } ],
            "path" -> KeyValuePattern[ "type" -> "string" ]
        },
        "required" -> { "name" }
    },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-Schema"
]

(* The tool call's labels name the skill, or the skill's file (see Tools/ToolCallLabels.wl). Without a front end, the
   labels are in English. The model doesn't write them: *)
VerificationTest[
    {
        Wolfram`Chatbook`Common`labelledToolQ @ $skillTool,
        Wolfram`Chatbook`Common`toolCallLabels[ $skillTool, "Model label", "Complete", <| "Parameters" -> # |> ] & /@ {
            <| "name" -> "sample-skill" |>,
            <| "name" -> "sample-skill", "path" -> "" |>,
            <| "name" -> "sample-skill", "path" -> "./skill.md" |>,
            <| "name" -> "sample-skill", "path" -> "references/guide.md" |>
        },
        Wolfram`Chatbook`Common`toolCallLabels[ $skillTool, Missing[ ], "Writing", <| "Parameters" -> <| "name" -> "sample-skill" |> |> ]
    },
    {
        False,
        {
            { "Using skill sample-skill", "Used skill sample-skill" },
            { "Using skill sample-skill", "Used skill sample-skill" },
            { "Using skill sample-skill", "Used skill sample-skill" },
            { "Reading skill file sample-skill:guide.md", "Read skill file sample-skill:guide.md" }
        },
        { _[ "ChatbookStrings", "FormattingToolLabelActiveActivateSkill" ], _[ "ChatbookStrings", _ ] }
    },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-Labels"
]

VerificationTest[
    activate // ClearAll;
    activate[ name_String ] := activate[ name, Missing[ "NoInput" ] ];
    activate[ name_String, path_ ] := $skillTool[ "Function" ][ <| "name" -> name, "path" -> path |> ];
    $sampleInstructions = activate[ "sample-skill" ],
    _String? (StringStartsQ[ "<skill_content name=\"sample-skill\">\n# Sample Skill\n" ]),
    SameTest -> MatchQ,
    TestID   -> "SkillTool-Instructions"
]

VerificationTest[
    StringContainsQ[ $sampleInstructions, # ] & /@ {
        "Skill directory: " <> $sampleSkillDir,
        "<file>references/guide.md</file>",
        "<file>scripts/run.wl</file>",
        ".env",
        "secret.txt",
        "cached.pyc",
        "name: sample-skill"
    },
    { True, True, True, False, False, False, False },
    SameTest -> SameQ,
    TestID   -> "SkillTool-Instructions-Content"
]

(* Optional parameters can arrive as Missing or empty strings, and SKILL.md can be requested explicitly: *)
VerificationTest[
    activate[ "sample-skill", # ] & /@ { "", "SKILL.md", "./SKILL.md", "skill.md", "." },
    ConstantArray[ $sampleInstructions, 5 ],
    SameTest -> SameQ,
    TestID   -> "SkillTool-Instructions-DefaultPath"
]

VerificationTest[
    activate[ "sample-skill", "references/guide.md" ],
    "<skill_file name=\"sample-skill\" path=\"references/guide.md\">\n# Guide\n\nThe guide code is 12345.\n</skill_file>",
    SameTest -> SameQ,
    TestID   -> "SkillTool-ReadFile"
]

VerificationTest[
    activate[ "sample-skill", # ] & /@ {
        "references\\guide.md",
        "./references/guide.md",
        FileNameJoin @ { $sampleSkillDir, "references", "guide.md" }
    },
    ConstantArray[ activate[ "sample-skill", "references/guide.md" ], 3 ],
    SameTest -> SameQ,
    TestID   -> "SkillTool-ReadFile-PathForms"
]

VerificationTest[
    activate[ "sample-skill", # ] & /@ {
        "../unnamed-skill/SKILL.md",
        "/etc/passwd",
        "~/.bashrc",
        ".env",
        ".hidden/secret.txt",
        "__pycache__/cached.pyc"
    },
    { KeyValuePattern @ { "Result" -> Failure[ "InvalidSkillPath", _ ], "String" -> _String? (StringStartsQ[ "Error: " ]) } .. },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-ReadFile-InvalidPaths"
]

VerificationTest[
    activate[ "sample-skill", "references/missing.md" ],
    KeyValuePattern @ {
        "Result" -> Failure[ "SkillFileNotFound", _ ],
        "String" -> _String? (StringContainsQ[ "Available files: data.bin, references/guide.md, scripts/run.wl" ])
    },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-ReadFile-NotFound"
]

VerificationTest[
    activate[ "sample-skill", "references" ],
    KeyValuePattern[ "Result" -> Failure[ "SkillPathIsDirectory", _ ] ],
    SameTest -> MatchQ,
    TestID   -> "SkillTool-ReadFile-Directory"
]

VerificationTest[
    activate[ "sample-skill", "data.bin" ],
    KeyValuePattern[ "Result" -> Failure[ "SkillFileNotText", _ ] ],
    SameTest -> MatchQ,
    TestID   -> "SkillTool-ReadFile-Binary"
]

VerificationTest[
    activate[ "does-not-exist" ],
    KeyValuePattern @ {
        "Result" -> Failure[ "SkillNotAvailable", _ ],
        "String" -> _String? (StringContainsQ[ "Available skills: resource-function-authoring, sample-skill" ])
    },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-SkillNotAvailable"
]

(* The files that a built-in skill's instructions refer to exist and can be read: *)
VerificationTest[
    activate[ "resource-function-authoring", # ] & /@ Union @ StringCases[
        activate[ "resource-function-authoring" ],
        "references/" ~~ (WordCharacter|"-").. ~~ ".md"
    ],
    { _String? (StringStartsQ[ "<skill_file name=\"resource-function-authoring\" path=\"references/" ]).. },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-BuiltInSkill-References"
]

(* The submission in the skill's reference looks for edits that the user has not accepted by the tags of the notebook tools: *)
VerificationTest[
    StringContainsQ[
        activate[ "resource-function-authoring", "references/check-and-deploy.md" ],
        "CellTags -> \"" <> # <> "\""
    ] & /@ { Wolfram`Chatbook`Tools`NotebookTools`Private`$diffTag, Wolfram`Chatbook`Tools`NotebookTools`Private`$editsBarTag },
    { True, True },
    SameTest -> SameQ,
    TestID   -> "SkillTool-BuiltInSkill-WaitingEdits"
]

(* The skill names the preferences option that turns notebook editing on by its label: *)
VerificationTest[
    StringContainsQ[
        activate[ "resource-function-authoring" ],
        First @ StringCases[
            ReadString @ FileNameJoin @ {
                ParentDirectory @ DirectoryName @ $TestFileName,
                "FrontEnd", "TextResources", "ChatbookStrings.tr"
            },
            "\"PreferencesContentNotebookEditingLabel\" -> " ~~ label: ("\"" ~~ Except[ "\"" ].. ~~ "\"") :> label
        ]
    ],
    True,
    SameTest -> SameQ,
    TestID   -> "SkillTool-BuiltInSkill-EditingOption-GH#2233"
]

(* Skills that were not loaded from a directory only have instructions: *)
VerificationTest[
    $memorySkill = Wolfram`Chatbook`Skills`Private`constructSkill @ <|
        "Name"             -> "memory-skill",
        "Description"      -> "A skill that only exists in memory.",
        "Location"         -> None,
        "Body"             -> "Remember this.",
        "Options"          -> { },
        "LLMPacletVersion" -> Wolfram`Chatbook`Skills`Private`$llmFunctionsVersion
    |>;
    $memoryTool = Wolfram`Chatbook`Skills`Private`makeSkillTool @ { $memorySkill };
    {
        $memoryTool[ "Function" ][ <| "name" -> "memory-skill" |> ],
        $memoryTool[ "Function" ][ <| "name" -> "memory-skill", "path" -> "references/guide.md" |> ]
    },
    {
        "<skill_content name=\"memory-skill\">\nRemember this.\n</skill_content>",
        KeyValuePattern[ "Result" -> Failure[ "SkillHasNoDirectory", _ ] ]
    },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-NoDirectory"
]

(* Files can only be read from directories that contain a SKILL.md file: *)
VerificationTest[
    Wolfram`Chatbook`Skills`Private`skillDirectory /@ { File @ $tempRoot, File @ $sampleSkillDir, None },
    { _Missing, $sampleSkillDir, _Missing },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-SkillDirectory"
]

(* Tool calls through LLMFunctions: *)
VerificationTest[
    GenerateLLMToolResponse[
        LLMConfiguration @ <| "Tools" -> { $skillTool } |>,
        LLMToolRequest[ "activate_skill", { "name" -> "sample-skill" } ]
    ][ "Output" ],
    $sampleInstructions,
    SameTest -> SameQ,
    TestID   -> "SkillTool-GenerateLLMToolResponse"
]

(* LLMFunctions gives a Failure (or, from Wolfram 16.0, a response that holds it), and the model gets its message: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`toolResponseString @ GenerateLLMToolResponse[
        LLMConfiguration @ <| "Tools" -> { $skillTool } |>,
        LLMToolRequest[ "activate_skill", { "name" -> "not-a-skill" } ]
    ],
    _String? (StringStartsQ[ "In the parameter \"name\", could not interpret value \"not-a-skill\"" ]),
    SameTest -> MatchQ,
    TestID   -> "SkillTool-GenerateLLMToolResponse-InvalidName"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Symbolic Links*)
(* A skill can contain links to files anywhere on the machine (e.g. from a cloned repository), which must not be
   readable through the skill tool: *)
VerificationTest[
    createLink // ClearAll;
    createLink[ target_String, link_String ] := RunProcess[ { "ln", "-s", target, link } ][ "ExitCode" ] === 0;

    $linksSupported = $OperatingSystem =!= "Windows";
    $outsideDir     = FileNameJoin @ { $tempRoot, "outside" };
    $linkedSkillDir = FileNameJoin @ { $tempRoot, "linked-skill" };

    writeTestFile[ FileNameJoin @ { $outsideDir, "secret.txt" }, "OUTSIDE-SECRET\n" ];
    writeTestFile[ FileNameJoin @ { $outsideDir, "SKILL.md" }, "---\nname: outside\ndescription: Outside.\n---\nOUTSIDE\n" ];
    writeTestFile[ FileNameJoin @ { $linkedSkillDir, "SKILL.md" }, "---\nname: linked-skill\ndescription: Links.\n---\nBody\n" ];
    writeTestFile[ FileNameJoin @ { $linkedSkillDir, "references", "guide.md" }, "INSIDE-GUIDE\n" ];
    writeTestFile[ FileNameJoin @ { $linkedSkillDir, ".env" }, "SECRET=1\n" ];

    If[ $linksSupported,
        AllTrue[
            {
                createLink[ "guide.md", FileNameJoin @ { $linkedSkillDir, "references", "inside.md" } ],
                createLink[ "../../outside/secret.txt", FileNameJoin @ { $linkedSkillDir, "references", "relative.md" } ],
                createLink[ FileNameJoin @ { $outsideDir, "secret.txt" }, FileNameJoin @ { $linkedSkillDir, "references", "absolute.md" } ],
                createLink[ "../outside", FileNameJoin @ { $linkedSkillDir, "outside-dir" } ],
                createLink[ "references", FileNameJoin @ { $linkedSkillDir, "refs" } ],
                createLink[ ".", FileNameJoin @ { $linkedSkillDir, "loop" } ],
                createLink[ ".env", FileNameJoin @ { $linkedSkillDir, "env.md" } ],
                createLink[ FileNameJoin @ { $tempRoot, "does-not-exist" }, FileNameJoin @ { $linkedSkillDir, "broken.md" } ],
                createLink[ $linkedSkillDir, FileNameJoin @ { $tempRoot, "linked-skill-alias" } ]
            },
            TrueQ
        ],
        True
    ],
    True,
    SameTest -> SameQ,
    TestID   -> "SymbolicLinks-Setup"
]

(* Links are only listed if they point to a readable file in the skill, and linked directories are not followed: *)
VerificationTest[
    If[ $linksSupported, Wolfram`Chatbook`Skills`Private`skillResourceFiles @ $linkedSkillDir, Missing[ "TestSkipped" ] ],
    Missing[ "TestSkipped" ] | { "references/guide.md", "references/inside.md" },
    SameTest -> MatchQ,
    TestID   -> "SymbolicLinks-Listing"
]

VerificationTest[
    If[ $linksSupported,
        $linkedTool = Wolfram`Chatbook`Skills`Private`makeSkillTool @ {
            Wolfram`Chatbook`Skills`Private`importSkill @ $linkedSkillDir
        };
        readLinked // ClearAll;
        readLinked[ path_String ] := $linkedTool[ "Function" ][ <| "name" -> "linked-skill", "path" -> path |> ];
        readLinked /@ { "references/inside.md", "refs/guide.md", "loop/references/guide.md" },
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | { _String? (StringContainsQ[ "INSIDE-GUIDE" ]).. },
    SameTest -> MatchQ,
    TestID   -> "SymbolicLinks-ReadInside"
]

VerificationTest[
    If[ $linksSupported,
        readLinked /@ { "references/relative.md", "references/absolute.md", "outside-dir/secret.txt", "env.md" },
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | {
        KeyValuePattern @ {
            "Result" -> Failure[ "SkillPathOutsideDirectory", _ ],
            "String" -> _String? (StringFreeQ[ "OUTSIDE-SECRET" | "SECRET=1" ])
        }..
    },
    SameTest -> MatchQ,
    TestID   -> "SymbolicLinks-ReadOutside"
]

VerificationTest[
    If[ $linksSupported, readLinked[ "broken.md" ], Missing[ "TestSkipped" ] ],
    Missing[ "TestSkipped" ] | KeyValuePattern[ "Result" -> Failure[ "SkillFileNotFound", _ ] ],
    SameTest -> MatchQ,
    TestID   -> "SymbolicLinks-BrokenLink"
]

(* The skill directory itself can be a link: *)
VerificationTest[
    If[ $linksSupported,
        Module[ { tool },
            tool = Wolfram`Chatbook`Skills`Private`makeSkillTool @ {
                Wolfram`Chatbook`Skills`Private`importSkill @ FileNameJoin @ { $tempRoot, "linked-skill-alias" }
            };
            tool[ "Function" ][ <| "name" -> "linked-skill", "path" -> # |> ] & /@ {
                "references/guide.md",
                "references/relative.md"
            }
        ],
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | {
        _String? (StringContainsQ[ "INSIDE-GUIDE" ]),
        KeyValuePattern[ "Result" -> Failure[ "SkillPathOutsideDirectory", _ ] ]
    },
    SameTest -> MatchQ,
    TestID   -> "SymbolicLinks-LinkedSkillDirectory"
]

(* SKILL.md itself cannot be a link to a file outside of the skill directory: *)
VerificationTest[
    If[ $linksSupported,
        Module[ { dir },
            dir = CreateDirectory @ FileNameJoin @ { $tempRoot, "linked-instructions" };
            createLink[ FileNameJoin @ { $outsideDir, "SKILL.md" }, FileNameJoin @ { dir, "SKILL.md" } ];
            Wolfram`Chatbook`Skills`Private`importSkill @ dir
        ],
        Missing[ "TestSkipped" ]
    ],
    Missing[ "TestSkipped" ] | Failure[ "InvalidSkill", _ ],
    SameTest -> MatchQ,
    TestID   -> "SymbolicLinks-SkillFile"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Skills Prompt*)
VerificationTest[
    $skillsPrompt = Wolfram`Chatbook`Common`getSkillsPrompt @ <|
        "ToolsEnabled" -> True,
        "ToolMethod"   -> Automatic,
        "Skills"       -> { $builtInSkill, $sampleSkill }
    |>,
    _String? (StringStartsQ[ "# Skills\n" ]),
    SameTest -> MatchQ,
    TestID   -> "SkillsPrompt"
]

VerificationTest[
    StringContainsQ[ $skillsPrompt, # ] & /@ {
        "activate_skill",
        "<available_skills>",
        "<name>resource-function-authoring</name>",
        "<name>sample-skill</name>",
        "<description>A sample skill for testing.</description>",
        "Read references/guide.md for details."
    },
    { True, True, True, True, True, False },
    SameTest -> SameQ,
    TestID   -> "SkillsPrompt-Content"
]

VerificationTest[
    Wolfram`Chatbook`Common`getSkillsPrompt @ <| "ToolsEnabled" -> True, "ToolMethod" -> "Simple", "Skills" -> { $sampleSkill } |>,
    _String? (StringContainsQ[ "call the /skill tool" ]),
    SameTest -> MatchQ,
    TestID   -> "SkillsPrompt-SimpleToolMethod"
]

VerificationTest[
    Wolfram`Chatbook`Common`getSkillsPrompt /@ {
        <| "ToolsEnabled" -> True, "Skills" -> { } |>,
        <| "ToolsEnabled" -> False, "Skills" -> { $sampleSkill } |>,
        <| "Skills" -> Automatic |>
    },
    { _Missing, _Missing, _Missing },
    SameTest -> MatchQ,
    TestID   -> "SkillsPrompt-NoSkills"
]

VerificationTest[
    Wolfram`Chatbook`Common`getSkillsPrompt @ <|
        "ToolsEnabled" -> True,
        "Skills"       -> {
            Wolfram`Chatbook`Skills`Private`constructSkill @ <|
                "Name"             -> "unescaped-skill",
                "Description"      -> "Use \"<b>this</b>\" &\n  that.",
                "Location"         -> None,
                "Body"             -> "Body",
                "Options"          -> { },
                "LLMPacletVersion" -> Wolfram`Chatbook`Skills`Private`$llmFunctionsVersion
            |>
        }
    |>,
    _String? (StringContainsQ[ "<description>Use \"<b>this</b>\" & that.</description>" ]),
    SameTest -> MatchQ,
    TestID   -> "SkillsPrompt-NoEscaping"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat Settings*)
VerificationTest[
    Wolfram`Chatbook`Common`$defaultChatSettings[ "Skills" ],
    Automatic,
    SameTest -> SameQ,
    TestID   -> "ChatSettings-Default"
]

(* The default persona requests the resource-function-authoring skill (see Persona Skills), so these tests use a persona
   with tools and without skills: *)
VerificationTest[
    $skillSettings = Wolfram`Chatbook`Common`resolveAutoSettings @ <|
        Wolfram`Chatbook`Common`$defaultChatSettings,
        "LLMEvaluator"    -> "PlainChat",
        "NotebookEditing" -> True,
        "Skills"          -> { "resource-function-authoring" }
    |>;
    {
        Wolfram`Chatbook`Skills`Private`skillName /@ $skillSettings[ "Skills" ],
        MemberQ[ Wolfram`Chatbook`Common`toolName /@ $skillSettings[ "Tools" ], "ActivateSkill" ]
    },
    { { "resource-function-authoring" }, True },
    SameTest -> SameQ,
    TestID   -> "ChatSettings-ResolveSkills"
]

VerificationTest[
    Wolfram`Chatbook`Common`makeCurrentRole[ $skillSettings ][ "Content" ],
    _String? (StringContainsQ[ "<available_skills>" ]),
    SameTest -> MatchQ,
    TestID   -> "ChatSettings-SystemPrompt"
]

(* The skill tool is removed again when skills are no longer used: *)
VerificationTest[
    $defaultSettings = Wolfram`Chatbook`Common`resolveAutoSettings @ <|
        Wolfram`Chatbook`Common`$defaultChatSettings,
        "LLMEvaluator" -> "PlainChat"
    |>;
    {
        $defaultSettings[ "Skills" ],
        MemberQ[ Wolfram`Chatbook`Common`toolName /@ $defaultSettings[ "Tools" ], "ActivateSkill" ],
        StringContainsQ[ Wolfram`Chatbook`Common`makeCurrentRole[ $defaultSettings ][ "Content" ], "available_skills" ]
    },
    { { }, False, False },
    SameTest -> SameQ,
    TestID   -> "ChatSettings-NoSkills"
]

(* The skill tool works with the "Simple" tool method, so it should not change the automatic choice of tool method: *)
VerificationTest[
    Wolfram`Chatbook`Common`skillToolQ /@ { $skillTool, First @ $DefaultTools, "ActivateSkill" },
    { True, False, False },
    SameTest -> SameQ,
    TestID   -> "ChatSettings-SkillToolQ"
]

VerificationTest[
    Wolfram`Chatbook`Settings`Private`simpleToolQ @ $skillTool,
    True,
    SameTest -> SameQ,
    TestID   -> "ChatSettings-SimpleToolQ"
]

VerificationTest[
    Wolfram`Chatbook`Settings`Private`chooseToolMethod /@ {
        <| "Tools" -> Values @ $DefaultTools |>,
        <| "Tools" -> Append[ Values @ $DefaultTools, $skillTool ] |>,
        <| "Tools" -> { $skillTool, LLMTool[ { "custom_tool", "A custom tool." }, { "x" -> "String" }, # & ] } |>
    },
    { "Simple", "Simple", Automatic },
    SameTest -> SameQ,
    TestID   -> "ChatSettings-ChooseToolMethod"
]

VerificationTest[
    $skillSettings[ "ToolMethod" ],
    $defaultSettings[ "ToolMethod" ],
    SameTest -> SameQ,
    TestID   -> "ChatSettings-ToolMethod"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Simple Tool Method*)
VerificationTest[
    Wolfram`Chatbook`Tools`Private`simpleToolSchema @ $skillTool,
    _String? (StringStartsQ[ "Activate Skill (/skill)\n" ]),
    SameTest -> MatchQ,
    TestID   -> "SimpleToolMethod-Schema"
]

VerificationTest[
    simpleSkillToolCall // ClearAll;
    simpleSkillToolCall[ response_String ] :=
        Module[ { request },
            request = Block[ { Wolfram`Chatbook`Common`$selectedTools = <| "ActivateSkill" -> $skillTool |> },
                Last @ Wolfram`Chatbook`Common`simpleToolRequestParser @ response
            ];
            GenerateLLMToolResponse[ LLMConfiguration @ <| "Tools" -> { $skillTool } |>, request ][ "Output" ]
        ];
    simpleSkillToolCall[ "I'll use the sample skill.\n\n/skill\nsample-skill\n" ],
    $sampleInstructions,
    SameTest -> SameQ,
    TestID   -> "SimpleToolMethod-Instructions"
]

VerificationTest[
    simpleSkillToolCall /@ {
        "/skill\nsample-skill\nreferences/guide.md\n",
        "/skill\nname: sample-skill\npath: references/guide.md\n"
    },
    { _String? (StringContainsQ[ "The guide code is 12345." ]).. },
    SameTest -> MatchQ,
    TestID   -> "SimpleToolMethod-ReadFile"
]

(* Instructions and files are longer than other tools' results are allowed to be ($toolResultStringLength), and they are
   complete in the model's context, both in the turn that reads them and in later turns: *)
VerificationTest[
    Wolfram`Chatbook`Common`withChatState @ Module[ { settings, container, results },
        settings = Wolfram`Chatbook`Common`resolveAutoSettings @ <|
            Wolfram`Chatbook`Common`$defaultChatSettings,
            "LLMEvaluator" -> "PlainChat",
            "Model"        -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>
        |>;
        container = <| "FullContent" -> "", "DynamicContent" -> "" |>;
        results = Table[
            container[ "FullContent" ] = container[ "FullContent" ] <> "\n/skill\nresource-function-authoring\n" <> path <> "\n/exec";
            With[ { result = activate[ "resource-function-authoring", path ] },
                Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, settings, result, "a1b2c3" ];
                result
            ],
            { path, { "", "references/evaluator-only.md" } }
        ];
        {
            StringLength @ results,
            Wolfram`Chatbook`Common`$toolResultStringLength,
            StringContainsQ[
                SelectFirst[
                    Wolfram`Chatbook`Common`constructMessages[
                        settings,
                        {
                            Cell[ "Hi", "ChatInput" ],
                            Cell[ "...", "ChatOutput", TaggingRules -> <| "CellToStringData" -> container[ "FullContent" ] |> ],
                            Cell[ "Thanks", "ChatInput" ]
                        }
                    ],
                    #[ "Role" ] === "Assistant" &
                ][ "Content" ],
                #
            ] & /@ results
        }
    ],
    { { Repeated[ _? (GreaterThan[ 2^13 ]), { 2 } ] }, 2^13, { True, True } },
    SameTest -> MatchQ,
    TestID   -> "SkillTool-CompleteResults-GH#2129"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Frontmatter*)
(* The YAML importer takes most of a second to load, so simple frontmatter is parsed without it: *)
VerificationTest[
    simpleYAML // ClearAll;
    simpleYAML[ yaml_String ] := Wolfram`Chatbook`Skills`Private`simpleYAML @ yaml;
    $simpleFrontmatter = {
        "name: my-skill\ndescription: Does things. Use it when asked (e.g. for tests), not otherwise.\nlicense: MIT",
        "# A comment\nname: my-skill\n\ndescription: \"Quoted: with a colon\"\nmetadata:\n  author: Some One\n  version: '1.0'",
        "name: my-skill\ndescription: x\nallowed-tools: Bash(git:*) Read"
    };
    simpleYAML /@ $simpleFrontmatter === (Quiet @ ImportString[ #, "YAML" ] & /@ $simpleFrontmatter),
    True,
    SameTest -> SameQ,
    TestID   -> "SimpleYAML-SameAsImporter"
]

(* Anything else is left to the YAML importer: *)
VerificationTest[
    simpleYAML /@ {
        "name: x\ndescription: |\n  block\n  text",
        "name: x\ndescription: >\n  folded",
        "name: x\ntags:\n  - a\n  - b",
        "name: x\ndescription: y # a comment",
        "name: x\ndescription: y\t# a comment",
        "name: x\ndescription: +.5",
        "name: x\ndescription: .inf",
        "name: x\ndescription: Use when: asked",
        "name: x\ndescription: \"an \\\" escape\"",
        "name: x\ndescription: 'it''s'",
        "name: x\nversion: 1.0",
        "name: x\nenabled: true",
        "name: x\nname: y",
        "  name: x",
        "name: [x]"
    },
    ConstantArray[ $Failed, 15 ],
    SameTest -> SameQ,
    TestID   -> "SimpleYAML-Fallback"
]

(* Built-in skills are imported in chats, so their frontmatter should not need the YAML importer: *)
VerificationTest[
    Select[
        FileNames[ "SKILL.md", $builtInSkillsDirectory, { 2 } ],
        Function[ file,
            With[
                {
                    lines = StringSplit[
                        Wolfram`Chatbook`Skills`Private`normalizeSkillText @ Wolfram`Chatbook`Skills`Private`readSkillText @ file,
                        "\n"
                    ]
                },
                ! AssociationQ @ simpleYAML @ StringRiffle[ TakeWhile[ Rest @ lines, StringTrim @ # =!= "---" & ], "\n" ]
            ]
        ]
    ],
    { },
    SameTest -> SameQ,
    TestID   -> "SimpleYAML-BuiltInSkills"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Persona Skills*)
(* The resource-function-authoring skill is opt-in: personas name it in their "Skills" lists, which each built-in persona
   with the WolframLanguageEvaluator tool does, except AgentOne and AgentOneCoder: those run through an API, without a
   notebook. "Skills" -> None in the chat's settings turns it off: *)
VerificationTest[
    Map[
        Wolfram`Chatbook`Skills`Private`skillName /@ Wolfram`Chatbook`Common`resolveAutoSettings[
            <| Wolfram`Chatbook`Common`$defaultChatSettings, "NotebookEditing" -> True, # |>
        ][ "Skills" ] &,
        {
            <| "LLMEvaluator" -> "NotebookAssistant" |>,
            <| "LLMEvaluator" -> "NotebookAssistant", "Skills" -> None |>,
            <| "LLMEvaluator" -> "PlainChat" |>
        }
    ],
    { { "resource-function-authoring" }, { }, { } },
    SameTest -> SameQ,
    TestID   -> "PersonaSkills-ResolveAutoSettings"
]

VerificationTest[
    $personaConfigurations = Association @ Map[
        FileNameTake[ #, { -2 } ] -> Get @ # &,
        FileNames[
            "LLMConfiguration.wl",
            FileNameJoin @ { PacletObject[ "Wolfram/Chatbook" ][ "Location" ], "LLMConfiguration", "Personas" },
            { 2 }
        ]
    ];
    {
        Sort @ Keys @ Select[
            $personaConfigurations,
            MemberQ[ Lookup[ #, "Tools", { } ], "WolframLanguageEvaluator" ] =!=
                MemberQ[ Lookup[ #, "Skills", { } ], "resource-function-authoring" ] &
        ],
        Count[ $personaConfigurations, KeyValuePattern[ "Skills" -> { ___, "resource-function-authoring", ___ } ] ] > 0
    },
    { { "AgentOne", "AgentOneCoder" }, True },
    SameTest -> SameQ,
    TestID   -> "PersonaSkills-EvaluatorPersonas"
]

(* The persona's list is merged with the chat's "Skills" setting: *)
VerificationTest[
    resolvedSkillNames @ Wolfram`Chatbook`Common`mergeChatSettings[ { <| "Skills" -> # |>, <| "Skills" -> { "resource-function-authoring", ParentList } |> } ][ "Skills" ] & /@
        { Automatic, { $sampleSkill } },
    { { "resource-function-authoring" }, { "resource-function-authoring", "sample-skill" } },
    SameTest -> SameQ,
    TestID   -> "PersonaSkills-Merge"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook Editing*)
(* Where notebook editing is a preview (a front end without snapshots, such as 15.0), a chat only has the
   resource-function-authoring skill, its tool and its catalog entry if the user turned notebook editing on. In the cloud,
   it never has them, and elsewhere the setting doesn't matter: *)
VerificationTest[
    Table[
        Block[
            {
                Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = where === "Preview",
                $CloudEvaluation = where === "Cloud"
            },
            With[
                {
                    settings = Wolfram`Chatbook`Common`resolveAutoSettings @ <|
                        Wolfram`Chatbook`Common`$defaultChatSettings,
                        "LLMEvaluator"    -> "NotebookAssistant",
                        "NotebookEditing" -> editing
                    |>
                },
                {
                    Wolfram`Chatbook`Skills`Private`skillName /@ settings[ "Skills" ],
                    MemberQ[ Wolfram`Chatbook`Common`toolName /@ settings[ "Tools" ], "ActivateSkill" ],
                    StringQ @ Wolfram`Chatbook`Common`getSkillsPrompt @ settings
                }
            ]
        ],
        { where, { "Desktop", "Preview", "Cloud" } },
        { editing, { Automatic, True, False } }
    ],
    With[ { on = { { "resource-function-authoring" }, True, True }, off = { { }, False, False } },
        { { on, on, on }, { off, on, off }, { off, off, off } }
    ],
    SameTest -> SameQ,
    TestID   -> "NotebookEditing-PersonaSkill"
]

(* Only the name is left out: other skills stay, and so does a skill that is given as an LLMSkill object or with All. *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = True },
        Map[
            Wolfram`Chatbook`Skills`Private`skillName /@ Wolfram`Chatbook`Common`resolveSkills[
                <| "ToolsEnabled" -> True, "Skills" -> # |>
            ][ "Skills" ] &,
            {
                "resource-function-authoring",
                { "resource-function-authoring", $sampleSkill, ParentList },
                { $builtInSkill },
                All
            }
        ]
    ],
    { { }, { "sample-skill" }, { "resource-function-authoring" }, Keys @ $DefaultSkills },
    SameTest -> SameQ,
    TestID   -> "NotebookEditing-OtherSkills"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook Skills*)
(* In sidebar and workspace chats, the skill of a resource definition notebook is activated with a turn message, once: *)
VerificationTest[
    notebookSkillMessages // ClearAll;
    notebookSkillMessages[ settings_, messages_, info_ ] :=
        Wolfram`Chatbook`Common`notebookSkillMessages[ settings, messages, NotebookObject[ "nb", "nb" ], info ];
    $rfaSettings = <| "Skills" -> Wolfram`Chatbook`Skills`Private`getSkills @ { "resource-function-authoring" } |>;
    $userMessages = { <| "Role" -> "User", "Content" -> "Add an example" |> };
    $rfaMessages = notebookSkillMessages[ $rfaSettings, $userMessages, <| "ResourceType" -> "Function" |> ],
    {
        KeyValuePattern @ {
            "Role"        -> "System",
            "Content"     -> _String? (StringContainsQ[ "<skill_content name=\"resource-function-authoring\">" ]),
            "Temporary"   -> True,
            "PromptCache" -> True
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookSkills-Activate"
]

(* Its files are read with the skill tool, which the message names for the chat's tool method: *)
VerificationTest[
    {
        StringContainsQ[ $rfaMessages[[ 1, "Content" ]], "use the activate_skill tool with the skill's name" ],
        StringContainsQ[
            notebookSkillMessages[ <| $rfaSettings, "ToolMethod" -> "Simple" |>, $userMessages, <| "ResourceType" -> "Function" |> ][[ 1, "Content" ]],
            "use the /skill tool with the skill's name"
        ]
    },
    { True, True },
    SameTest -> SameQ,
    TestID   -> "NotebookSkills-SkillTool"
]

VerificationTest[
    {
        (* already added in an earlier turn: *)
        notebookSkillMessages[ $rfaSettings, Join[ $userMessages, $rfaMessages ], <| "ResourceType" -> "Function" |> ],
        (* another kind of notebook: *)
        notebookSkillMessages[ $rfaSettings, $userMessages, <| "ResourceType" -> "Prompt" |> ],
        notebookSkillMessages[ $rfaSettings, $userMessages, <| |> ],
        (* the chat doesn't have the skill: *)
        notebookSkillMessages[ <| "Skills" -> { } |>, $userMessages, <| "ResourceType" -> "Function" |> ],
        notebookSkillMessages[ <| |>, $userMessages, Automatic ]
    },
    ConstantArray[ { }, 5 ],
    SameTest -> SameQ,
    TestID   -> "NotebookSkills-NotActivated"
]

(* The result of an earlier activate_skill tool call is complete in the chat history, so it's not added again. A user
   message that looks like one doesn't count: *)
VerificationTest[
    notebookSkillMessages[
        $rfaSettings,
        Append[ $userMessages, <| "Role" -> #, "Content" -> "<skill_content name=\"resource-function-authoring\">\n..." |> ],
        <| "ResourceType" -> "Function" |>
    ] & /@ { "Assistant", "User" },
    { { }, $rfaMessages },
    SameTest -> SameQ,
    TestID   -> "NotebookSkills-EarlierToolCall"
]

(* Without the notebook information (a sidebar chat), the notebook's type is read from the front end in the first turn
   only, since the chat is about the notebook that it belongs to: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`definitionNotebookType, reads = 0 },
        Wolfram`Chatbook`Common`definitionNotebookType[ _NotebookObject ] := (reads++; "Function");
        {
            Length @ notebookSkillMessages[ $rfaSettings, $userMessages, Automatic ],
            notebookSkillMessages[
                $rfaSettings,
                Append[ $userMessages, <| "Role" -> "System", "Content" -> "...", "NotebookContext" -> True |> ],
                Automatic
            ],
            reads
        }
    ],
    { 1, { }, 1 },
    SameTest -> SameQ,
    TestID   -> "NotebookSkills-SidebarFirstTurn"
]

(* The notebook context says what kind of notebook it is: *)
VerificationTest[
    Wolfram`Chatbook`ChatModes`Context`Private`getNotebookMetadataString0[
        <| "NotebookObject" -> NotebookObject[ "nb", "nb" ], "WindowTitle" -> "MyFunction.nb", "ResourceType" -> "Function" |>
    ],
    _String? (StringContainsQ[ "\nResourceType: Function (a resource definition notebook)" ]),
    SameTest -> MatchQ,
    TestID   -> "NotebookSkills-Metadata"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GenerateLLMConfiguration*)
VerificationTest[
    $config = Quiet[
        GenerateLLMConfiguration[ "NotebookAssistant", <| "Skills" -> { $sampleSkill } |> ],
        LLMServices`Defaults`Private`LLMFunctions::llmrstrt
    ],
    HoldPattern @ LLMConfiguration[ _Association? AssociationQ, ___ ],
    SameTest -> MatchQ,
    TestID   -> "GenerateLLMConfiguration-Skills"
]

VerificationTest[
    MemberQ[ #[ "Data" ][ "CanonicalName" ] & /@ $config[ "Tools" ], "ActivateSkill" ],
    True,
    SameTest -> SameQ,
    TestID   -> "GenerateLLMConfiguration-Skills-Tool"
]

VerificationTest[
    StringContainsQ[ StringJoin @ Select[ $config[ "Prompts" ], StringQ ], "<name>sample-skill</name>" ],
    True,
    SameTest -> SameQ,
    TestID   -> "GenerateLLMConfiguration-Skills-Prompt"
]

(* The NotebookAssistant persona opts into the resource-function-authoring skill (see Persona Skills), and settings
   can turn skills off: *)
VerificationTest[
    Map[
        MemberQ[
            #[ "Data" ][ "CanonicalName" ] & /@ GenerateLLMConfiguration[ "NotebookAssistant", # ][ "Tools" ],
            "ActivateSkill"
        ] &,
        { <| "NotebookEditing" -> True |>, <| "NotebookEditing" -> True, "Skills" -> None |> }
    ],
    { True, False },
    SameTest -> SameQ,
    TestID   -> "GenerateLLMConfiguration-PersonaSkills"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    DeleteDirectory[ $tempRoot, DeleteContents -> True ],
    Null,
    SameTest -> SameQ,
    TestID   -> "Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)
