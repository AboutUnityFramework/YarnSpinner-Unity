$ErrorActionPreference = 'Stop'
# Each historical branch supplies its own compiler and dependencies.
Get-ChildItem Runtime/DLLs -Filter '*.dll' | Where-Object Name -NotLike 'System.*' | ForEach-Object {
    [void][Reflection.Assembly]::LoadFrom($_.FullName)
}

function Test-YarnFixture([string[]]$Paths, [string[]]$Nodes, [string[]]$Lines) {
    $files = [string[]](Resolve-Path -LiteralPath $Paths).Path
    $job = [Yarn.Compiler.CompilationJob]::CreateFromFiles($files)
    $result = [Yarn.Compiler.Compiler]::Compile($job)
    foreach ($diagnostic in $result.Diagnostics) {
        if ($diagnostic.Severity -eq 'Error') { throw "$diagnostic" }
    }
    foreach ($node in $Nodes) {
        if (!$result.Program.Nodes.ContainsKey($node)) { throw "Missing node $node in $Paths" }
    }
    foreach ($line in $Lines) {
        if (!$result.StringTable.ContainsKey("line:$line")) { throw "Missing line $line in $Paths" }
    }
    Write-Host "Compiled $Paths"
    return $result
}

$resources = 'Tests/Editor/Editor Test Resources'
$original = Test-YarnFixture "$resources/TestYarnScript.yarn" Start,Exit '0e3dc4b','0967160','04e806e','0901fb2'
$modified = Test-YarnFixture "$resources/TestYarnScript-Modified.yarn" Start,Exit '0e3dc4b','04e806e','0901fb2','a1b2c3'
if ($modified.StringTable.ContainsKey('line:0967160') -or $original.StringTable.ContainsKey('line:a1b2c3')) {
    throw 'The modified fixture must replace the removed line ID.'
}

# Compile with the project declarations, including $laps.
$dialogue = Test-YarnFixture @('Tests/Runtime/Tests.yarnproject', 'Tests/Runtime/DialogueRunnerTest.yarn') Start,Exit,VariableTest '0e3dc4b','0967160'
$variables = Test-YarnFixture 'Tests/Runtime/VariableStorageTestScript.yarn' Start '03d22b8','0de8b02'
if (!$dialogue.Program.InitialValues.ContainsKey('$laps')) { throw 'Missing $laps' }
$values = $variables.Program.InitialValues
if ($values['$stringVar'].StringValue -ne 'hello' -or $values['$boolVar'].BoolValue -ne $false -or
    [Math]::Abs($values['$floatVar'].FloatValue - 420.1) -gt 0.001) {
    throw 'Unexpected initial variable values'
}
Write-Host 'PASS: four Yarn compiler fixtures (not Unity EditMode/PlayMode tests)'
