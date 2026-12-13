param([string]$Root = (Split-Path $PSScriptRoot -Parent), [string[]]$Folders = @('docs', 'TestData'))
# Odświeża w <Root>\KSeF-Viewer.sln foldery rozwiązania (Solution Folders) odwzorowujące wskazane katalogi,
# tak aby były widoczne w Solution Explorer. Uruchom ponownie po dodaniu/usunięciu plików w tych katalogach
# (najlepiej przy zamkniętej solucji w Visual Studio):
#     powershell -ExecutionPolicy Bypass -File tools\Update-SolutionFolders.ps1
# GUID-y są deterministyczne (MD5 ścieżki), więc ponowne uruchomienie daje ten sam wynik.
$ErrorActionPreference = 'Stop'
$sln = Join-Path $Root 'KSeF-Viewer.sln'
$text = [IO.File]::ReadAllText($sln)
$folderType = '{2150E333-8FDC-42A3-9474-1A3956D46DE8}'
$md5 = [Security.Cryptography.MD5]::Create()
function Get-PathGuid([string]$p) { '{' + ([guid]::new($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes("KSeF-Viewer:" + $p.ToLower())))).ToString().ToUpper() + '}' }

# usuń poprzednio wygenerowane wpisy (dla wskazanych folderów)
$projects = New-Object Text.StringBuilder
$nested = New-Object Text.StringBuilder
$guids = @()
foreach ($top in $Folders) {
  $dirs = @(Get-Item -LiteralPath (Join-Path $Root $top)) + @(Get-ChildItem -LiteralPath (Join-Path $Root $top) -Recurse -Directory | Sort-Object FullName)
  foreach ($d in $dirs) {
    $rel = $d.FullName.Substring($Root.Length).TrimStart('\')
    $g = Get-PathGuid $rel; $guids += $g
    [void]$projects.Append("Project(`"$folderType`") = `"$($d.Name)`", `"$($d.Name)`", `"$g`"`r`n")
    $files = @(Get-ChildItem -LiteralPath $d.FullName -File | Where-Object { $_.Name -ne '.gitkeep' } | Sort-Object Name)
    if ($files.Count -gt 0) {
      [void]$projects.Append("`tProjectSection(SolutionItems) = preProject`r`n")
      foreach ($f in $files) { $fr = $f.FullName.Substring($Root.Length).TrimStart('\'); [void]$projects.Append("`t`t$fr = $fr`r`n") }
      [void]$projects.Append("`tEndProjectSection`r`n")
    }
    [void]$projects.Append("EndProject`r`n")
    if ($rel.Contains('\')) {
      $parent = Get-PathGuid (Split-Path $rel -Parent)
      [void]$nested.Append("`t`t$g = $parent`r`n")
    }
  }
}
# usuń stare wpisy o tych GUID-ach
foreach ($g in $guids) {
  $text = [regex]::Replace($text, "Project\(`"$([regex]::Escape($folderType))`"\)[^\r\n]*$([regex]::Escape($g))`"\r\n(?:(?!EndProject\r\n)[\s\S])*?EndProject\r\n", '')
  $text = [regex]::Replace($text, "\t\t$([regex]::Escape($g)) = \{[^}]+\}\r\n", '')
}
$text = [regex]::Replace($text, "\tGlobalSection\(NestedProjects\) = preSolution\r\n\tEndGlobalSection\r\n", '')
# wstaw projekty przed "Global"
$idx = $text.IndexOf("Global`r`n")
$text = $text.Insert($idx, $projects.ToString())
# NestedProjects
if ($text -match "GlobalSection\(NestedProjects\) = preSolution\r\n") {
  $text = $text -replace "(GlobalSection\(NestedProjects\) = preSolution\r\n)", ('$1' + $nested.ToString().Replace('$','$$'))
} else {
  $sec = "`tGlobalSection(NestedProjects) = preSolution`r`n" + $nested.ToString() + "`tEndGlobalSection`r`n"
  $i2 = $text.IndexOf("`tGlobalSection(ExtensibilityGlobals)")
  $text = $text.Insert($i2, $sec)
}
[IO.File]::WriteAllText($sln, $text, (New-Object Text.UTF8Encoding($true)))
"folders: $($guids.Count)"
