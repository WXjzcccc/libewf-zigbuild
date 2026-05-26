# Script that synchronizes the local library dependencies
#
# Version: 20180125

Param (
	[switch]$UseHead = $false,
	[string]$WinFlexBisonPath = "..\win_flex_bison",
	[string[]]$LocalLibs = @()
)

$GitUrlPrefix = "https://github.com/libyal"
If (-Not ${LocalLibs} -or ${LocalLibs}.Count -eq 0)
{
	$LocalLibs = "libbfio libcaes libcdata libcdatetime libcerror libcfile libclocale libcnotify libcpath libcsplit libcthreads libfcache libfdata libfdatetime libfguid libfvalue libhmac libodraw libsmdev libsmraw libuna"
	$LocalLibs = ${LocalLibs} -split " "
}
ElseIf (${LocalLibs}.Count -eq 1)
{
	$LocalLibs = ${LocalLibs}[0] -split "[, ]+"
}

$Git = "git"
$WinFlex = Join-Path -Path ${WinFlexBisonPath} -ChildPath "win_flex.exe"
$WinBison = Join-Path -Path ${WinFlexBisonPath} -ChildPath "win_bison.exe"

Function Invoke-NativeCommand
{
	Param (
		[string]$Command,
		[string[]]$Arguments,
		[string]$Description,
		[switch]$PrintOutput
	)

	$Output = & ${Command} @Arguments 2>&1
	$ExitCode = ${LASTEXITCODE}

	If (${PrintOutput} -and ${Output})
	{
		${Output} | ForEach-Object { Write-Host ${_} }
	}

	If (${ExitCode} -ne 0)
	{
		If (${Description})
		{
			Write-Error "${Description} failed with exit code ${ExitCode}"
		}
		Else
		{
			Write-Error "${Command} failed with exit code ${ExitCode}"
		}

		If (${Output})
		{
			${Output} | ForEach-Object { Write-Error ${_} }
		}
		Exit ${ExitCode}
	}
	Return ${Output}
}

ForEach (${LocalLib} in ${LocalLibs})
{
	# Split will return an array of a single empty string when LocalLibs is empty.
	If (-Not (${LocalLib}))
	{
		Continue
	}
	$GitUrl = "${GitUrlPrefix}/${LocalLib}.git"

	# PowerShell will raise NativeCommandError if git writes to stdout or stderr
	# therefore 2>&1 is added and the output is stored in a variable.
	$Output = Invoke-NativeCommand -Command ${Git} -Arguments @("clone", ${GitUrl}, "${LocalLib}-${pid}") -Description "git clone ${GitUrl}"

	Push-Location "${LocalLib}-${pid}"

	Try
	{
		$Output = Invoke-NativeCommand -Command ${Git} -Arguments @("fetch", "--quiet", "--all", "--tags", "--prune") -Description "git fetch ${GitUrl}"

		$LatestTag = Invoke-NativeCommand -Command ${Git} -Arguments @("describe", "--tags", "--abbrev=0") -Description "git describe ${GitUrl}"

		If (${LatestTag} -and -not ${UseHead})
		{
			Write-Host "Synchronizing: ${LocalLib} from ${GitUrl} tag ${LatestTag}"

			$Output = Invoke-NativeCommand -Command ${Git} -Arguments @("checkout", "--quiet", "tags/${LatestTag}") -Description "git checkout ${GitUrl} tags/${LatestTag}"
		}
		Else
		{
			Write-Host "Synchronizing: ${LocalLib} from ${GitUrl} HEAD"
		}
	}
	Finally
	{
		Pop-Location
	}
	If (Test-Path ${LocalLib}-${pid})
	{
		$LocalLibVersion = Get-Content -Path ${LocalLib}-${pid}\configure.ac | select -skip 4 -first 1 | % { $_ -Replace " \[","" } | % { $_ -Replace "\],","" }

		If (Test-Path ${LocalLib})
		{
			Remove-Item -Path ${LocalLib} -Force -Recurse
		}
		New-Item -ItemType directory -Path ${LocalLib} -Force | Out-Null

		If (Test-Path ${LocalLib})
		{
			Copy-Item -Path ${LocalLib}-${pid}\${LocalLib}\*.[chly] -Destination ${LocalLib}\
			Get-Content -Path ${LocalLib}-${pid}\${LocalLib}\${LocalLib}_definitions.h.in | % { $_ -Replace "@VERSION@",${LocalLibVersion} } | Out-File -Encoding ascii ${LocalLib}\${LocalLib}_definitions.h
		}
		Remove-Item -Path ${LocalLib}-${pid} -Force -Recurse

		$NamePrefix = ""

		ForEach (${DirectoryElement} in Get-ChildItem -Path "${LocalLib}\*.l")
		{
			$OutputFile = ${DirectoryElement} -Replace ".l$",".c"

			$NamePrefix = Split-Path -path ${DirectoryElement} -leaf
			$NamePrefix = ${NamePrefix} -Replace ".l$","_"

			# PowerShell will raise NativeCommandError if win_flex writes to stdout or stderr
			# therefore 2>&1 is added and the output is stored in a variable.
			$Output = Invoke-NativeCommand -Command ${WinFlex} -Arguments @("-Cf", ${DirectoryElement}) -Description "win_flex ${DirectoryElement}" -PrintOutput

			# Moving manually sicne win_flex -o <filename> does not provide the expected behavior.
			Move-Item "lex.yy.c" ${OutputFile} -force
		}

		ForEach (${DirectoryElement} in Get-ChildItem -Path "${LocalLib}\*.y")
		{
			$OutputFile = ${DirectoryElement} -Replace ".y$",".c"

			# PowerShell will raise NativeCommandError if win_bison writes to stdout or stderr
			# therefore 2>&1 is added and the output is stored in a variable.
			$Output = Invoke-NativeCommand -Command ${WinBison} -Arguments @("-d", "-v", "-l", "-p", ${NamePrefix}, "-o", ${OutputFile}, ${DirectoryElement}) -Description "win_bison ${DirectoryElement}" -PrintOutput
		}
	}
}

