# Script to fetch external dependencies (zlib, bzip2) for DLL builds
Param(
	[switch]$UseHead = $false
)

$ExternalDir = "external"
New-Item -ItemType Directory -Path ${ExternalDir} -Force | Out-Null

# -----------------------------------------------------------
# Zlib
# -----------------------------------------------------------
$ZlibDir = "${ExternalDir}\zlib"
if (-not (Test-Path "${ZlibDir}\zlib.h"))
{
	Write-Host "Fetching zlib source..."

	$ZlibUrl = "https://github.com/madler/zlib/releases/download/v1.3.1/zlib131.zip"
	$ZlibZip = "${ExternalDir}\zlib.zip"

	try {
		Invoke-WebRequest -Uri ${ZlibUrl} -OutFile ${ZlibZip} -ErrorAction Stop
	} catch {
		Write-Host "zlib download failed, trying alternate URL..."
		$ZlibUrl = "https://zlib.net/zlib131.zip"
		Invoke-WebRequest -Uri ${ZlibUrl} -OutFile ${ZlibZip} -ErrorAction Stop
	}

	$ZlibTmp = "${ExternalDir}\zlib_tmp"
	New-Item -ItemType Directory -Path ${ZlibTmp} -Force | Out-Null
	Expand-Archive -Path ${ZlibZip} -DestinationPath ${ZlibTmp} -Force

	# Find the extracted directory (zlib-1.3.1 or similar)
	$ZlibSrc = Get-ChildItem "${ZlibTmp}" -Directory | Select-Object -First 1
	if ($ZlibSrc) {
		New-Item -ItemType Directory -Path ${ZlibDir} -Force | Out-Null
		Copy-Item -Path "${ZlibSrc}\FullName\*" -Destination ${ZlibDir} -Recurse -Force
	}
	Remove-Item -Path ${ZlibTmp} -Recurse -Force -ErrorAction SilentlyContinue
	Remove-Item -Path ${ZlibZip} -Force -ErrorAction SilentlyContinue
	Write-Host "zlib source fetched to ${ZlibDir}"
}
else {
	Write-Host "zlib source already present at ${ZlibDir}"
}

# -----------------------------------------------------------
# Bzip2
# -----------------------------------------------------------
$Bzip2Dir = "${ExternalDir}\bzip2"
if (-not (Test-Path "${Bzip2Dir}\bzlib.h"))
{
	Write-Host "Fetching bzip2 source..."

	$Bzip2Url = "https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz"
	$Bzip2Tgz = "${ExternalDir}\bzip2.tar.gz"
	$Bzip2Tar = "${ExternalDir}\bzip2.tar"

	try {
		Invoke-WebRequest -Uri ${Bzip2Url} -OutFile ${Bzip2Tgz} -ErrorAction Stop
	} catch {
		Write-Host "bzip2 download from sourceware failed, trying GitHub mirror..."
		$Bzip2Url = "https://github.com/libyal/bzip2/archive/refs/tags/bzip2-1.0.8.tar.gz"
		Invoke-WebRequest -Uri ${Bzip2Url} -OutFile ${Bzip2Tgz} -ErrorAction Stop
	}

	# Extract tar.gz -> tar -> directory
	if (Get-Command tar -ErrorAction SilentlyContinue) {
		$Bzip2Tmp = "${ExternalDir}\bzip2_tmp"
		New-Item -ItemType Directory -Path ${Bzip2Tmp} -Force | Out-Null
		tar -xzf ${Bzip2Tgz} -C ${Bzip2Tmp}

		$Bzip2Src = Get-ChildItem "${Bzip2Tmp}" -Directory | Select-Object -First 1
		if ($Bzip2Src) {
			New-Item -ItemType Directory -Path ${Bzip2Dir} -Force | Out-Null
			Copy-Item -Path "${Bzip2Src}\FullName\*" -Destination ${Bzip2Dir} -Recurse -Force
		}
		Remove-Item -Path ${Bzip2Tmp} -Recurse -Force -ErrorAction SilentlyContinue
	} else {
		Write-Host "Warning: tar not found, bzip2 source may not be fully extracted. Install tar or extract manually."
	}
	Remove-Item -Path ${Bzip2Tgz} -Force -ErrorAction SilentlyContinue
	Remove-Item -Path ${Bzip2Tar} -Force -ErrorAction SilentlyContinue
	Write-Host "bzip2 source fetched to ${Bzip2Dir}"
}
else {
	Write-Host "bzip2 source already present at ${Bzip2Dir}"
}
