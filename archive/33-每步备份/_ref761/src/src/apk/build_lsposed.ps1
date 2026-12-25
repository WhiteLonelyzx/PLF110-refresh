$ErrorActionPreference = 'Continue'
# PLF110 设置页刷新率扩展（LSPosed 模块）构建脚本
#   工具链已随工程带上：rrmod\sdk\build-tools\34.0.0（aapt2/zipalign/apksigner/d8.jar）+ platforms\android-34\android.jar
#   找不到本地 sdk 时退回旧路径（那个 .trae-cn 临时工作目录，可能被清理）
$PROJ = $PSScriptRoot
if (-not $PROJ) { $PROJ = Split-Path -Parent $MyInvocation.MyCommand.Path }
$LOCAL_SDK = Join-Path $PROJ 'sdk'
$OLD_SDK   = 'C:\Users\yzx20\.trae-cn\work\6a9ad5ca597bd12165afb9a7\tools\sdk'
$SDK = if (Test-Path $LOCAL_SDK) { $LOCAL_SDK } else { $OLD_SDK }
$BT  = Join-Path $SDK 'build-tools\34.0.0'
$AJ  = Join-Path $SDK 'platforms\android-34\android.jar'
$JDK = if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin' } else { 'C:\Program Files\Microsoft\jdk-25.0.3.9-hotspot\bin' }
Write-Host "SDK = $SDK"
Write-Host "JDK = $JDK"
if (-not (Test-Path (Join-Path $BT 'aapt2.exe'))) { Write-Host ' 找不到 aapt2，SDK 路径不对，停止'; exit 1 }

$clip = Join-Path $PROJ 'build\classes'
$stubCls = Join-Path $PROJ 'build\stubs'
$dex = Join-Path $PROJ 'build\dex'
Remove-Item -Recurse -Force $clip,$stubCls,$dex -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $clip,$stubCls,$dex | Out-Null

# 1) 编译（必须 source/target 8，否则 build-tools 34 的 d8 会内部报错）
$srcs  = @(Get-ChildItem (Join-Path $PROJ 'src')   -Recurse -Filter *.java | ForEach-Object { $_.FullName })
$stubs = @(Get-ChildItem (Join-Path $PROJ 'stubs') -Recurse -Filter *.java | ForEach-Object { $_.FullName })
& (Join-Path $JDK 'javac.exe') -encoding UTF-8 -nowarn -source 8 -target 8 -cp $AJ -d $clip @($srcs + $stubs) 2>&1 | Select-Object -First 10
& (Join-Path $JDK 'javac.exe') -encoding UTF-8 -nowarn -source 8 -target 8 -d $stubCls @stubs 2>&1 | Select-Object -First 3

# 2) Xposed 桩打成 jar，只作为 --classpath（绝不能进 dex）
Add-Type -AssemblyName System.IO.Compression.FileSystem
$jar = Join-Path $PROJ 'build\xposed-stubs.jar'
if (Test-Path $jar) { Remove-Item $jar }
$z = [System.IO.Compression.ZipFile]::Open($jar,'Create')
Get-ChildItem $stubCls -Recurse -Filter *.class | ForEach-Object {
  $rel = $_.FullName.Substring($stubCls.Length + 1) -replace '\\','/'
  [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $_.FullName, $rel) | Out-Null
}
$z.Dispose()

# 3) 把桩从 class 目录剔除后 dex（注意：d8 8.x 解析不了方法内匿名类，代码里一律用具名内部类）
Get-ChildItem $clip -Recurse -Directory | Where-Object { $_.FullName -match 'xposed|callbacks' } | ForEach-Object { Remove-Item -Recurse -Force $_.FullName }
$our = @(Get-ChildItem $clip -Recurse -Filter *.class | ForEach-Object { $_.FullName })
& (Join-Path $JDK 'java.exe') -cp (Join-Path $BT 'lib\d8.jar') com.android.tools.r8.D8 --release --lib $AJ --classpath $jar --min-api 29 --output $dex @our 2>&1 | Select-Object -First 6
if (-not (Test-Path (Join-Path $dex 'classes.dex'))) { Write-Host 'DEX FAILED'; exit 1 }

# 4) 清单与资源
$base = Join-Path $PROJ 'build\base.apk'
if (Test-Path $base) { Remove-Item $base }
& (Join-Path $BT 'aapt2.exe') link -o $base -I $AJ --manifest (Join-Path $PROJ 'AndroidManifest.xml') --min-sdk-version 29 --target-sdk-version 34 2>&1 | Select-Object -First 4

# 5) 塞入 classes.dex 与 assets/xposed_init
$zip = [System.IO.Compression.ZipFile]::Open($base, 'Update')
foreach ($pair in @(@((Join-Path $dex 'classes.dex'),'classes.dex'), @((Join-Path $PROJ 'assets\xposed_init'),'assets/xposed_init'))) {
  $e = $zip.Entries | Where-Object { $_.FullName -eq $pair[1] }
  if ($e) { $e.Delete() }
  [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $pair[0], $pair[1], [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
}
$zip.Dispose()

# 6) 对齐 + 签名（同一把 key，手机可直接覆盖安装）
$aligned = Join-Path $PROJ 'build\aligned.apk'
& (Join-Path $BT 'zipalign.exe') -f -p 4 $base $aligned 2>&1 | Select-Object -First 2
$out = Join-Path $PROJ 'plf110-rate.apk'
if (Test-Path $out) { Remove-Item $out }
& (Join-Path $BT 'apksigner.bat') sign --ks (Join-Path $PROJ 'key.jks') --ks-pass pass:plf110 --key-pass pass:plf110 --out $out $aligned 2>&1 | Select-String -Pattern 'Signed' | Select-Object -First 1
Write-Host ("APK OK -> {0}  ({1:N0} bytes)" -f $out, (Get-Item $out).Length)
