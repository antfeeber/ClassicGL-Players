# ClassicGL preview updater (Windows PowerShell 5.1).
param([string]$InstallFolder='', [switch]$ChooseFolder, [switch]$SelfTest)
$ErrorActionPreference='Stop'
function Is-Reparse([string]$path){
 if(!(Test-Path -LiteralPath $path)){return $false}
 return [bool]((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)
}
function Test-Game([string]$folder){
 return ((Test-Path -LiteralPath (Join-Path $folder 'build\ClassicGL.exe') -PathType Leaf) -and !(Is-Reparse $folder))
}
function Get-Installed([string]$folder){
 $dirs=Join-Path $folder 'versions'
 $pointer=Join-Path $folder 'installed-version.txt'
 if((Test-Path -LiteralPath $pointer -PathType Leaf) -and !(Is-Reparse $pointer)){
  $v=([string](Get-Content -LiteralPath $pointer -TotalCount 1)).Trim()
  if($v -match '^[0-9]{17}$' -and (Test-Game (Join-Path $dirs $v))){return @{Version=$v;Game=(Join-Path $dirs $v)}}
 }
 if((Test-Path -LiteralPath $dirs -PathType Container) -and !(Is-Reparse $dirs)){
  $candidate=Get-ChildItem -LiteralPath $dirs -Directory | Where-Object {$_.Name -match '^[0-9]{17}$' -and (Test-Game $_.FullName)} | Sort-Object Name -Descending | Select-Object -First 1
  if($candidate){return @{Version=$candidate.Name;Game=$candidate.FullName}}
 }
 if(Test-Game $folder){return @{Version='';Game=$folder}}
 return $null
}
function Copy-SaveTree([string]$source,[string]$target){
 if(!(Test-Path -LiteralPath $source -PathType Container)){return}
 if(Is-Reparse $source){throw "Cannot migrate linked data directory: $source"}
 if(Test-Path -LiteralPath $target){throw 'New package unexpectedly contains player data'}
 New-Item -ItemType Directory -Path $target|Out-Null
 foreach($item in Get-ChildItem -LiteralPath $source -Force){
  if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Cannot migrate linked player data: $($item.Name)"}
  $dest=Join-Path $target $item.Name
  if($item.PSIsContainer){Copy-SaveTree $item.FullName $dest}
  else{Copy-Item -LiteralPath $item.FullName -Destination $dest -Force}
 }
}
function Set-InstalledVersion([string]$folder,[string]$v){
 $pointer=Join-Path $folder 'installed-version.txt'
 $tmp=Join-Path $folder ('.pointer-'+[guid]::NewGuid().ToString('N'))
 try{
  Set-Content -LiteralPath $tmp -Value $v -Encoding ASCII
  if(Test-Path -LiteralPath $pointer){
   if(Is-Reparse $pointer){throw 'Linked version pointer is unsupported'}
   [IO.File]::Replace($tmp,$pointer,($pointer+'.previous-'+[guid]::NewGuid().ToString('N')))
  }else{[IO.File]::Move($tmp,$pointer)}
 }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
}
function Install-Launcher([string]$folder){
 # The separate setup can target an existing folder without first overwriting its launcher.
 if([IO.Path]::GetFullPath($folder).TrimEnd('\') -ieq [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\')){return}
 $backup=Join-Path $folder ('.launcher-backup-'+[guid]::NewGuid().ToString('N'))
 New-Item -ItemType Directory -Path $backup|Out-Null
 $files=@('Updater.ps1','ClassicGL.vbs','PLAY.bat')
 foreach($name in $files){
  $source=Join-Path $PSScriptRoot $name
  $target=Join-Path $folder $name
  if(!(Test-Path -LiteralPath $source -PathType Leaf) -or (Is-Reparse $target)){throw "Cannot replace launcher $name"}
  if(Test-Path -LiteralPath $target){Copy-Item -LiteralPath $target -Destination $backup}
 }
 $changed=@()
 try{
  foreach($name in $files){
   $target=Join-Path $folder $name
   $new=Join-Path $folder ('.launcher-'+[guid]::NewGuid().ToString('N'))
   Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $new
   try{
    if(Test-Path -LiteralPath $target){[IO.File]::Replace($new,$target,$null)}else{[IO.File]::Move($new,$target)}
    $changed+=@($name)
   }finally{if(Test-Path -LiteralPath $new){Remove-Item -LiteralPath $new -Force}}
  }
 }catch{
  foreach($name in $changed){
   $target=Join-Path $folder $name; $original=Join-Path $backup $name
   if(Test-Path -LiteralPath $original){Copy-Item -LiteralPath $original -Destination $target -Force}else{Remove-Item -LiteralPath $target -Force}
  }
  throw
 }
}
if($SelfTest){
 $sandbox=Join-Path ([IO.Path]::GetTempPath()) ('ClassicGL-updater-test-'+[guid]::NewGuid().ToString('N'))
 try{
  $a='20261127081148502';$b='20261128112703712'
  foreach($game in @($sandbox,(Join-Path $sandbox "versions\$a"),(Join-Path $sandbox "versions\$b"))){
   New-Item -ItemType Directory -Path (Join-Path $game 'build') -Force|Out-Null
   Set-Content -LiteralPath (Join-Path $game 'build\ClassicGL.exe') -Value 'test only'
  }
  Set-InstalledVersion $sandbox $a
  if((Get-Installed $sandbox).Version -ne $a){throw 'Valid active version not respected'}
  Set-InstalledVersion $sandbox '00000000000000000'
  if((Get-Installed $sandbox).Version -ne $b){throw 'Missing pointer recovery failed'}
  $legacy=Join-Path $sandbox 'legacy'
  New-Item -ItemType Directory -Path (Join-Path $legacy 'build') -Force|Out-Null
  Set-Content -LiteralPath (Join-Path $legacy 'build\ClassicGL.exe') -Value 'test'
  if((Get-Installed $legacy).Game -ne $legacy){throw 'Legacy installation not detected'}
  $data=Join-Path $legacy 'data';$save=Join-Path $data 'society\run-1'
  New-Item -ItemType Directory -Path $save -Force|Out-Null
  Set-Content -LiteralPath (Join-Path $save 'checkpoint-1.json') -Value '{"saved":true}'
  $target=Join-Path $sandbox 'copied'
  Copy-SaveTree $data $target
  if(!(Test-Path -LiteralPath (Join-Path $target 'society\run-1\checkpoint-1.json')) -or !(Test-Path -LiteralPath (Join-Path $save 'checkpoint-1.json'))){throw 'Save copy failed'}
  $rejected=$false
  try{Copy-SaveTree $data $target}catch{$rejected=$true}
  if(!$rejected){throw 'Existing data overwrite was not rejected'}
  Set-InstalledVersion $sandbox $b
  if((Get-Installed $sandbox).Version -ne $b){throw 'Pointer activation failed'}
  Write-Host 'Updater migration, recovery, save protection and activation self-test passed.'
 }finally{if(Test-Path -LiteralPath $sandbox){Remove-Item -LiteralPath $sandbox -Recurse -Force}}
 exit 0
}
$root=$PSScriptRoot
$base='https://github.com/antfeeber/ClassicGL-Players/releases/download/multiplayer-test/'
$lock=$null;$form=$null;$stage=$null;$download=$null
try{
 if($ChooseFolder){
  Add-Type -AssemblyName System.Windows.Forms
  $dialog=New-Object Windows.Forms.FolderBrowserDialog
  $dialog.Description='Select the root folder of your existing ClassicGL installation (the folder containing PLAY.bat or versions).'
  $dialog.ShowNewFolderButton=$false
  try{if($dialog.ShowDialog() -ne [Windows.Forms.DialogResult]::OK){exit 0};$InstallFolder=$dialog.SelectedPath}finally{$dialog.Dispose()}
 }
 if($InstallFolder){$root=(Resolve-Path -LiteralPath $InstallFolder).Path}
 if((Test-Path -LiteralPath (Join-Path $root '.git')) -or (Test-Path -LiteralPath (Join-Path $root 'src\main.cpp'))){throw 'Select the player installation, not the developer source repository.'}
 $versions=Join-Path $root 'versions'
 if((Is-Reparse $root) -or (Is-Reparse $versions)){throw 'Linked installation directories are unsupported'}
 if($InstallFolder -and !(Get-Installed $root)){throw 'The selected folder does not contain an existing ClassicGL game'}
 New-Item -ItemType Directory -Force -Path $versions|Out-Null
 $lock=[IO.File]::Open((Join-Path $root 'player.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
 # Avoid migrating saves while the old game is running.
 foreach($process in Get-Process -Name ClassicGL -ErrorAction SilentlyContinue){
  try{$path=$process.Path}catch{$path=$null}
  if($path -and $path.StartsWith(($root.TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)){throw 'Close ClassicGL in this folder before updating.'}
 }
 Add-Type -AssemblyName System.Windows.Forms
 Add-Type -AssemblyName System.Drawing
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
 $form=New-Object Windows.Forms.Form
 $form.Text='ClassicGL';$form.StartPosition='CenterScreen';$form.ClientSize=New-Object Drawing.Size(460,130)
 $form.FormBorderStyle='FixedDialog';$form.MaximizeBox=$false;$form.ControlBox=$false
 $form.BackColor=[Drawing.Color]::Black;$form.ForeColor=[Drawing.Color]::White
 $label=New-Object Windows.Forms.Label;$label.Text='Checking for updates...';$label.SetBounds(20,68,420,44);$label.TextAlign='MiddleCenter'
 $bar=New-Object Windows.Forms.ProgressBar;$bar.SetBounds(20,35,420,22);$bar.Minimum=0;$bar.Maximum=100
 $form.Controls.AddRange(@($label,$bar));$form.Show()
 function Status([int]$n,[string]$s){$bar.Value=[Math]::Max(0,[Math]::Min(100,$n));$label.Text=$s;$form.Refresh();[Windows.Forms.Application]::DoEvents()}
 function Fetch([string]$url,[string]$file,[long]$max,[long]$expected=0){
  $req=[Net.HttpWebRequest]::Create($url);$req.UserAgent='ClassicGL-Updater';$req.Timeout=20000;$req.ReadWriteTimeout=20000;$req.AllowAutoRedirect=$true;$req.CachePolicy=New-Object Net.Cache.RequestCachePolicy([Net.Cache.RequestCacheLevel]::NoCacheNoStore)
  $res=$req.GetResponse()
  try{
   if($res.ResponseUri.Scheme -ne 'https' -or $res.ContentLength -gt $max){throw 'Invalid download response'}
   $input=$res.GetResponseStream();$out=[IO.File]::Create($file)
   try{
    $buf=New-Object byte[] 65536;$total=0L
    while(($n=$input.Read($buf,0,$buf.Length)) -gt 0){
     $total+=$n;if($total -gt $max){throw 'Download exceeds limit'};$out.Write($buf,0,$n)
     if($expected -gt 0){Status ([int]([Math]::Min(99,100*$total/$expected))) ('Downloading game: '+[Math]::Round($total/1MB,1)+' / '+[Math]::Round($expected/1MB,1)+' MB')}
    }
    if($expected -gt 0 -and $total -ne $expected){throw 'Download size mismatch'}
   }finally{$out.Dispose();$input.Dispose()}
  }finally{$res.Dispose()}
 }
 $installed=Get-Installed $root
 $current=if($installed){[string]$installed.Version}else{''}
 $game=if($installed){$installed.Game}else{$null}
 $canInstall=$true
 $feedFile=Join-Path $root ('feed-'+[guid]::NewGuid().ToString('N')+'.tmp')
 try{
  Fetch ($base+'classicgl-update.json') $feedFile 16384
  $feed=Get-Content -LiteralPath $feedFile -Raw|ConvertFrom-Json
  $v=[string]$feed.version
  $name=[string]$feed.filename
  $sha=[string]$feed.sha256
  $size=[long]$feed.bytes
  if($feed.schema -ne 1 -or $feed.channel -cne 'multiplayer-test' -or $v -notmatch '^[0-9]{17}$' -or $name -cne ('ClassicGL-Multiplayer-'+$v+'.zip') -or $sha -notmatch '^[a-fA-F0-9]{64}$' -or $size -lt 1 -or $size -gt 300MB){throw 'Invalid multiplayer update feed'}
 }catch{
  if(!$game){throw ('Update feed unavailable and no installed game was found. '+$_.Exception.Message)}
  $canInstall=$false
  Status 100 'Update unavailable; keeping installed game.'
  Write-Warning $_.Exception.Message
 }finally{Remove-Item -LiteralPath $feedFile -Force -ErrorAction SilentlyContinue}
 if($canInstall -and (!$current -or [string]::CompareOrdinal($v,$current) -gt 0)){
  try{
  $download=Join-Path $root ('download-'+[guid]::NewGuid().ToString('N')+'.zip')
  Status 0 'Downloading ClassicGL update...'
  Fetch ($base+$name) $download 300MB $size
  Status 100 'Verifying update...'
  if((Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash -ine $sha){throw 'Update SHA-256 mismatch'}
  $stage=Join-Path $versions ('.stage-'+[guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $stage|Out-Null
  $archive=[IO.Compression.ZipFile]::OpenRead($download)
  try{
   $seen=@{};$total=0L
   if($archive.Entries.Count -gt 10000){throw 'Too many files'}
   foreach($entry in $archive.Entries){
    if($entry.PSObject.Properties['ExternalAttributes']){
     $kind=($entry.ExternalAttributes -shr 16) -band 0xF000
     if($kind -eq 0xA000){throw 'Archive contains a symbolic link'}
    }
    $n=$entry.FullName.Replace('\','/')
    if(!$n.StartsWith('ClassicGL-Network-Lab/',[StringComparison]::Ordinal)){throw 'Unexpected package root'}
    $rel=$n.Substring('ClassicGL-Network-Lab/'.Length).TrimEnd('/')
    if(!$rel){continue}
    $parts=$rel.Split('/')
    foreach($part in $parts){if(!$part -or $part -eq '.' -or $part -eq '..' -or $part -match '[<>:"|?*\x00-\x1f]' -or $part.EndsWith('.') -or $part.EndsWith(' ') -or $part -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|$)'){throw 'Unsafe archive entry'}}
    if($parts[0] -notin @('build','src','assets','licenses','PLAY.bat','ClassicGL.vbs','README.txt','BUILD-INFO.txt','SHA256SUMS.txt')){throw 'Unexpected package file'}
    if($seen.ContainsKey($rel)){throw 'Duplicate archive entry'};$seen[$rel]=$true
    $total+=$entry.Length;if($total -gt 512MB){throw 'Expanded package too large'}
    $target=Join-Path $stage ($rel.Replace('/','\'))
    if($n.EndsWith('/')){New-Item -ItemType Directory -Force -Path $target|Out-Null;continue}
    New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent)|Out-Null
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$target,$false)
   }
  }finally{$archive.Dispose()}
  foreach($required in @('build\ClassicGL.exe','build\runtime-files.txt','src\crash_reporter.ps1','BUILD-INFO.txt','SHA256SUMS.txt')){if(!(Test-Path -LiteralPath (Join-Path $stage $required) -PathType Leaf)){throw "Missing $required"}}
  foreach($line in Get-Content -LiteralPath (Join-Path $stage 'build\runtime-files.txt')){
   $dll=([string]$line).Trim()
   if($dll -notmatch '^[A-Za-z0-9_+.-]+\.dll$' -or $dll -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|$)'){throw "Invalid runtime library filename: $dll"}
   if(!(Test-Path -LiteralPath (Join-Path $stage "build\$dll") -PathType Leaf)){throw "Missing runtime library: $dll"}
  }
  Status 100 'Checking installed game...'
  $psi=New-Object Diagnostics.ProcessStartInfo
  $psi.FileName=Join-Path $stage 'build\ClassicGL.exe';$psi.WorkingDirectory=$stage;$psi.Arguments='--bundle-check';$psi.UseShellExecute=$false
  $check=[Diagnostics.Process]::Start($psi)
  try{if(!$check.WaitForExit(60000)){$check.Kill();throw 'Update smoke test timed out'};if($check.ExitCode -ne 0){throw 'Update smoke test failed'}}finally{$check.Dispose()}
  # Copy the active game's data (including Society) without modifying the original.
  if($game){Status 100 'Preserving saved worlds and settings...';Copy-SaveTree (Join-Path $game 'data') (Join-Path $stage 'data')}
  $final=Join-Path $versions $v
  $prior=$null
  if(Test-Path -LiteralPath $final){
   if(Is-Reparse $final){throw 'Version directory is a link'}
   # Preserve a completed download from an interrupted activation, including its saves.
   $prior=Join-Path $versions ('.retained-'+$v+'-'+[guid]::NewGuid().ToString('N'))
   Move-Item -LiteralPath $final -Destination $prior
  }
  try{
   Move-Item -LiteralPath $stage -Destination $final;$stage=$null
   Set-InstalledVersion $root $v
  }catch{
   if($prior -and !(Test-Path -LiteralPath $final)){Move-Item -LiteralPath $prior -Destination $final}
   throw
  }
  $current=$v;$game=$final
  }catch{
   if(!$game){throw}
   Status 100 'Update failed; keeping installed game.'
   Write-Warning $_.Exception.Message
   [Windows.Forms.MessageBox]::Show(('Update could not be installed. Your previous game and saves are unchanged. '+$_.Exception.Message),'ClassicGL','OK','Warning')|Out-Null
  }
 }elseif($canInstall -and $current -and [string]::CompareOrdinal($v,$current) -lt 0){
  Status 100 'Installed game is newer; no downgrade.'
 }
 if(!$game){throw 'No playable game was found'}
 if($current){
  # Restore a missing pointer if a previously installed version was recovered.
  $pointer=Join-Path $root 'installed-version.txt'
  if(!(Test-Path -LiteralPath $pointer) -or ([string](Get-Content -LiteralPath $pointer -TotalCount 1)).Trim() -ne $current){Set-InstalledVersion $root $current}
  if($InstallFolder){Install-Launcher $root}
 }
 Status 100 'Starting ClassicGL...'
 $form.Close();$form.Dispose();$form=$null
 $ps=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
 $env:CLASSICGL_PERF_OUTPUT=Join-Path $root 'performance-reports'
 $reporter=Join-Path $game 'src\crash_reporter.ps1'
 if(Test-Path -LiteralPath $reporter -PathType Leaf){
  $p=Start-Process -FilePath $ps -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"'+$reporter+'"')) -WorkingDirectory $game -WindowStyle Hidden -Wait -PassThru
 }else{$p=Start-Process -FilePath (Join-Path $game 'build\ClassicGL.exe') -WorkingDirectory $game -Wait -PassThru}
 if($p.ExitCode -ne 0){throw 'Game exited abnormally. See crash-reports in the installed version folder.'}
}catch{
 try{Add-Type -AssemblyName System.Windows.Forms;[Windows.Forms.MessageBox]::Show($_.Exception.Message,'ClassicGL','OK','Warning')|Out-Null}catch{Write-Host $_}
 exit 1
}finally{
 if($form){$form.Dispose()}
 if($stage -and (Test-Path -LiteralPath $stage)){Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue}
 if($download){Remove-Item -LiteralPath $download -Force -ErrorAction SilentlyContinue}
 if($lock){$lock.Dispose()}
}
