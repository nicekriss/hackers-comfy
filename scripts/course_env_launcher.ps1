[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8; $OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

$ScriptDir = $PSScriptRoot
$ToolRoot = Split-Path -Parent $ScriptDir
$LogDir = Join-Path $ToolRoot "logs"
if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LauncherLog = Join-Path $LogDir "launcher_debug.log"
$script:CurrentStep = 0
$script:RunningProcess = $null
$script:LogTimer = $null
$script:RunLogPath = $null

$Steps = @(
    @{
        Title = "강의 환경을 한 번에 준비합니다"
        Copy = "Stability Matrix는 이 도구가 공식 릴리스 v2.15.7을 자동으로 받고, Stability Matrix 안에서는 ComfyUI 0.17.0을 설치한 뒤 커스텀노드를 강의 촬영 기준으로 맞춥니다."
        Eyebrow = "STEP 0"
        Action = "Stability Matrix 고정 버전 받기"
        ActionCopy = "공식 GitHub 릴리스에서 강의 기준 Stability Matrix를 다운로드하고, 선택한 로컬 드라이브의 SM 폴더에 압축을 풉니다."
        Button = "0번 실행하기"
        Script = "scripts\install_stability_matrix.ps1"
        Args = @("-NonInteractive")
        Ready = "> 준비됨`r`n> 0_스태빌리티매트릭스_받기.bat 과 같은 작업을 실행합니다."
    },
    @{
        Title = "ComfyUI 0.17.0과 노드를 강의 기준으로 맞춥니다"
        Copy = "Stability Matrix에서 ComfyUI 0.17.0을 설치한 뒤, 본체 commit과 커스텀노드 버전을 강의 촬영 환경으로 고정합니다."
        Eyebrow = "STEP 1"
        Action = "ComfyUI 0.17.0 + 커스텀노드 고정"
        ActionCopy = "Stability Matrix에서 ComfyUI 0.17.0 설치를 먼저 끝낸 뒤 실행하세요. 실행 전 Stability Matrix와 ComfyUI는 모두 종료합니다."
        Button = "1번 실행하기"
        Script = "scripts\install_course_custom_nodes.ps1"
        Args = @("-NonInteractive", "-Mode", "1")
        Ready = "> 준비됨`r`n> 먼저 Stability Matrix에서 ComfyUI 0.17.0을 설치하세요.`r`n> 설치가 끝나면 Stability Matrix와 ComfyUI를 종료하고 1번을 실행합니다."
    },
    @{
        Title = "설치가 맞게 끝났는지 확인합니다"
        Copy = "검증 도구가 설치된 커스텀노드 버전을 확인하고, 강의 기준과 다른 항목이 있는지 보여줍니다."
        Eyebrow = "STEP 2"
        Action = "설치 상태 확인"
        ActionCopy = "OK 15 / FAILED 0이 보이면 강의와 같은 커스텀노드 환경으로 맞춰진 상태입니다."
        Button = "2번 실행하기"
        Script = "scripts\verify_course_env.ps1"
        Args = @("-NonInteractive")
        Ready = "> 준비됨`r`n> 2_설치상태_확인하기.bat 과 같은 작업을 실행합니다."
    }
)

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="ComfyUI Course Environment Tool"
        Width="1120" Height="780" MinWidth="1120" MinHeight="780"
        WindowStartupLocation="CenterScreen"
        WindowStyle="None"
        ResizeMode="NoResize"
        AllowsTransparency="True"
        Background="Transparent"
        FontFamily="Malgun Gothic">
  <Window.Resources>
    <SolidColorBrush x:Key="Black" Color="#080808"/>
    <SolidColorBrush x:Key="Blue" Color="#006FEE"/>
    <SolidColorBrush x:Key="Green" Color="#65A407"/>
    <SolidColorBrush x:Key="Lime" Color="#C9EF00"/>
    <SolidColorBrush x:Key="Muted" Color="#526173"/>
    <SolidColorBrush x:Key="Line" Color="#D5E4F7"/>
    <SolidColorBrush x:Key="SoftBlue" Color="#EAF3FF"/>
    <SolidColorBrush x:Key="SoftGreen" Color="#F2F9EA"/>
    <Style TargetType="Button">
      <Setter Property="Height" Value="42"/>
      <Setter Property="Padding" Value="22,0"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Cursor" Value="Hand"/>
    </Style>
  </Window.Resources>

  <Border Margin="0" Background="White" BorderBrush="{StaticResource Line}" BorderThickness="1" CornerRadius="18">
    <Border.Effect>
      <DropShadowEffect Color="#4C74A8" BlurRadius="28" ShadowDepth="8" Opacity="0.28"/>
    </Border.Effect>
    <Grid ClipToBounds="True">
      <Grid.RowDefinitions>
        <RowDefinition Height="54"/>
        <RowDefinition Height="*"/>
      </Grid.RowDefinitions>

      <Grid x:Name="TopBar" Grid.Row="0" Background="{StaticResource Black}">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="24,0,0,0">
          <Ellipse Width="12" Height="12" Fill="#FF5F57" Margin="0,0,8,0"/>
          <Ellipse Width="12" Height="12" Fill="#FFBD2E" Margin="0,0,8,0"/>
          <Ellipse Width="12" Height="12" Fill="#28C840" Margin="0,0,18,0"/>
          <TextBlock Text="ComfyUI Course Environment Tool" Foreground="White" FontWeight="Bold" FontSize="13" VerticalAlignment="Center"/>
        </StackPanel>
        <TextBlock Text="강의 기준 고정 설치" Foreground="{StaticResource Lime}" FontWeight="Bold" FontSize="13" VerticalAlignment="Center" HorizontalAlignment="Right" Margin="0,0,92,0"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,18,0">
          <TextBlock x:Name="MinButton" Text="─" Foreground="White" FontSize="15" FontWeight="Bold" Width="30" TextAlignment="Center" Cursor="Hand"/>
          <TextBlock x:Name="CloseButton" Text="×" Foreground="White" FontSize="18" FontWeight="Bold" Width="30" TextAlignment="Center" Cursor="Hand"/>
        </StackPanel>
      </Grid>

      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="258"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <Border Grid.Column="0" Background="#F8FBFF" BorderBrush="{StaticResource Line}" BorderThickness="0,0,1,0">
          <Grid Margin="28,32,28,24">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="36"/>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
              <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <StackPanel Grid.Row="0">
              <TextBlock Text="해커스 ComfyUI" FontSize="20" FontWeight="Black" Foreground="#050505"/>
              <TextBlock Text="강의환경 설치 도구" FontSize="15" FontWeight="Bold" Foreground="{StaticResource Blue}" Margin="0,6,0,0"/>
              <Border Width="68" Height="5" Background="{StaticResource Lime}" CornerRadius="3" HorizontalAlignment="Left" Margin="0,18,0,0"/>
            </StackPanel>

            <StackPanel Grid.Row="2">
              <Border x:Name="Nav0" BorderBrush="{StaticResource Blue}" BorderThickness="2" Background="{StaticResource SoftBlue}" CornerRadius="8" Padding="14,12" Margin="0,0,0,14" Cursor="Hand">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="34"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <Border Width="32" Height="32" CornerRadius="16" Background="{StaticResource Blue}">
                    <TextBlock Text="0" Foreground="White" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="12,0,0,0">
                    <TextBlock Text="Stability Matrix" FontSize="13" FontWeight="Black"/>
                    <TextBlock Text="v2.15.7 받기" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,4,0,0"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="Nav1" BorderBrush="{StaticResource Green}" BorderThickness="1" Background="White" CornerRadius="8" Padding="14,12" Margin="0,0,0,14" Cursor="Hand">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="34"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <Border Width="32" Height="32" CornerRadius="16" Background="{StaticResource Green}">
                    <TextBlock Text="1" Foreground="White" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="12,0,0,0">
                    <TextBlock Text="Course Fix" FontSize="13" FontWeight="Black"/>
                    <TextBlock Text="ComfyUI 0.17.0 + 노드" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,4,0,0"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="Nav2" BorderBrush="{StaticResource Blue}" BorderThickness="1" Background="White" CornerRadius="8" Padding="14,12" Margin="0,0,0,14" Cursor="Hand">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="34"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <Border Width="32" Height="32" CornerRadius="16" Background="{StaticResource Blue}">
                    <TextBlock Text="2" Foreground="White" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="12,0,0,0">
                    <TextBlock Text="Verify" FontSize="13" FontWeight="Black"/>
                    <TextBlock Text="설치 상태 확인" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,4,0,0"/>
                  </StackPanel>
                </Grid>
              </Border>

              <Border x:Name="ReturnNav" Visibility="Collapsed" BorderBrush="{StaticResource Black}" BorderThickness="1" Background="White" CornerRadius="8" Padding="14,12" Cursor="Hand">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="34"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <Border Width="32" Height="32" CornerRadius="16" Background="{StaticResource Black}">
                    <TextBlock Text="B" Foreground="White" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="12,0,0,0">
                    <TextBlock Text="설치로 돌아가기" FontSize="13" FontWeight="Black"/>
                    <TextBlock Text="현재 단계 화면으로 복귀" FontSize="12" Foreground="{StaticResource Muted}" Margin="0,4,0,0"/>
                  </StackPanel>
                </Grid>
              </Border>
            </StackPanel>

            <TextBlock Grid.Row="4" Text="버튼을 누르면 실제 작업이&#x0a;이 창 안의 로그로 표시됩니다.&#x0a;설치 중 창을 닫지 마세요." Foreground="{StaticResource Muted}" FontSize="13" LineHeight="20"/>
          </Grid>
        </Border>

        <Grid Grid.Column="1">
          <ScrollViewer x:Name="InstallView" Visibility="Visible" VerticalScrollBarVisibility="Disabled" HorizontalScrollBarVisibility="Disabled">
            <StackPanel Margin="32,24,32,20">
              <TextBlock x:Name="MainTitle" FontSize="31" FontWeight="Black" Foreground="#050505" TextWrapping="Wrap"/>
              <TextBlock x:Name="MainCopy" Foreground="{StaticResource Muted}" FontSize="15" LineHeight="22" TextWrapping="Wrap" Margin="0,8,0,0"/>

              <Grid Margin="0,18,0,0">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="1.35*"/>
                  <ColumnDefinition Width="28"/>
                  <ColumnDefinition Width="0.85*"/>
                </Grid.ColumnDefinitions>

                <Border Grid.Column="0" BorderBrush="{StaticResource Blue}" BorderThickness="2" CornerRadius="12" Padding="24,18" Background="White">
                  <StackPanel>
                    <TextBlock x:Name="StepLabel" Foreground="{StaticResource Blue}" FontSize="13" FontWeight="Black"/>
                    <TextBlock x:Name="ActionTitle" FontSize="22" FontWeight="Black" Foreground="#050505" TextWrapping="Wrap" Margin="0,8,0,0"/>
                    <TextBlock x:Name="ActionCopy" Foreground="{StaticResource Muted}" FontSize="14" LineHeight="20" TextWrapping="Wrap" Margin="0,10,0,0"/>
                    <StackPanel Orientation="Horizontal" Margin="0,16,0,0">
                      <Button x:Name="RunButton" Content="0번 실행하기" Background="{StaticResource Blue}" Foreground="White" BorderBrush="{StaticResource Blue}" MinWidth="172"/>
                      <Button x:Name="GuideButton" Content="가이드 열기" Background="White" Foreground="{StaticResource Green}" BorderBrush="{StaticResource Green}" MinWidth="150" Margin="12,0,0,0"/>
                    </StackPanel>
                  </StackPanel>
                </Border>

                <Border Grid.Column="2" BorderBrush="{StaticResource Line}" BorderThickness="1" CornerRadius="12" Padding="24,18" Background="#F8FBFF">
                  <StackPanel>
                    <TextBlock Text="고정 버전 정보" FontSize="19" FontWeight="Black"/>
                    <Grid Margin="0,16,0,0">
                      <Grid.RowDefinitions><RowDefinition Height="28"/><RowDefinition Height="28"/><RowDefinition Height="28"/></Grid.RowDefinitions>
                      <TextBlock Grid.Row="0" Text="●  Stability Matrix        v2.15.7" Foreground="{StaticResource Blue}" FontSize="13"/>
                      <TextBlock Grid.Row="1" Text="●  ComfyUI                 0.17.0" Foreground="{StaticResource Green}" FontSize="13"/>
                      <TextBlock Grid.Row="2" Text="●  Custom Nodes            15개" Foreground="{StaticResource Blue}" FontSize="13"/>
                    </Grid>
                    <Border Height="1" Background="{StaticResource Line}" Margin="0,8,0,12"/>
                    <TextBlock Text="설치 드라이브" FontSize="13" FontWeight="Bold" Foreground="#050505"/>
                    <ComboBox x:Name="DriveBox" Height="34" Margin="0,8,0,0" FontSize="14"/>
                    <TextBlock x:Name="InstallPathText" Text="설치 위치: D:\SM" Foreground="{StaticResource Muted}" FontSize="12" Margin="0,8,0,0" TextWrapping="Wrap"/>
                  </StackPanel>
                </Border>
              </Grid>

              <Border Background="{StaticResource Black}" CornerRadius="10" Padding="22,14" Margin="0,18,0,0">
                <StackPanel>
                  <TextBlock Text="실행 로그" Foreground="{StaticResource Lime}" FontSize="13" FontWeight="Black"/>
                  <TextBox x:Name="LogBox" Margin="0,8,0,0" Height="235" Background="{StaticResource Black}" Foreground="#EAF3FF" BorderThickness="0" FontFamily="Consolas" FontSize="13" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" IsReadOnly="True"/>
                </StackPanel>
              </Border>
            </StackPanel>
          </ScrollViewer>

          <ScrollViewer x:Name="GuideView" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
            <StackPanel Margin="40,36,40,28">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="170"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="설치 가이드" FontSize="38" FontWeight="Black"/>
                  <TextBlock Text="왼쪽의 설치 단계는 그대로 두고, 오른쪽 공간에서 안내를 확인합니다. 실제 설치는 각 단계의 실행 버튼으로 진행합니다." Foreground="{StaticResource Muted}" FontSize="16" LineHeight="25" TextWrapping="Wrap" Margin="0,12,20,0"/>
                </StackPanel>
                <Button x:Name="BackButton" Grid.Column="1" Content="설치로 돌아가기" Background="White" Foreground="{StaticResource Green}" BorderBrush="{StaticResource Green}" VerticalAlignment="Top"/>
              </Grid>

              <UniformGrid Columns="2" Margin="0,30,0,0">
                <Border BorderBrush="{StaticResource Blue}" Background="{StaticResource SoftBlue}" BorderThickness="1" CornerRadius="10" Padding="20,18" Margin="0,0,14,14">
                  <StackPanel><TextBlock Text="1. Git 설치" FontWeight="Bold" FontSize="16"/><TextBlock Text="git-scm.com에서 Windows용 Git을 설치합니다. 설치 옵션은 기본값 그대로 진행합니다." Foreground="{StaticResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/></StackPanel>
                </Border>
                <Border BorderBrush="{StaticResource Line}" BorderThickness="1" CornerRadius="10" Padding="20,18" Margin="0,0,0,14">
                  <StackPanel><TextBlock Text="2. 도구 받기" FontWeight="Bold" FontSize="16"/><TextBlock Text="강의에서 안내하는 레포 주소를 git clone으로 받아 도구 폴더로 들어갑니다." Foreground="{StaticResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/></StackPanel>
                </Border>
                <Border BorderBrush="{StaticResource Green}" Background="{StaticResource SoftGreen}" BorderThickness="1" CornerRadius="10" Padding="20,18" Margin="0,0,14,14">
                  <StackPanel><TextBlock Text="3. Stability Matrix 받기" FontWeight="Bold" FontSize="16"/><TextBlock Text="0번 버튼이 공식 릴리스 v2.15.7을 자동 다운로드합니다. 직접 최신 버전을 받지 않습니다." Foreground="{StaticResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/></StackPanel>
                </Border>
                <Border BorderBrush="{StaticResource Line}" BorderThickness="1" CornerRadius="10" Padding="20,18" Margin="0,0,0,14">
                  <StackPanel><TextBlock Text="4. ComfyUI 설치" FontWeight="Bold" FontSize="16"/><TextBlock Text="Stability Matrix 안에서 ComfyUI를 설치할 때 버전은 0.17.0으로 선택합니다." Foreground="{StaticResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/></StackPanel>
                </Border>
                <Border BorderBrush="{StaticResource Line}" BorderThickness="1" CornerRadius="10" Padding="20,18" Margin="0,0,14,14">
                  <StackPanel><TextBlock Text="5. 강의 버전 맞추기" FontWeight="Bold" FontSize="16"/><TextBlock Text="1번 버튼을 눌러 ComfyUI commit과 커스텀노드 15개를 강의 기준으로 고정합니다." Foreground="{StaticResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/></StackPanel>
                </Border>
                <Border BorderBrush="{StaticResource Blue}" Background="{StaticResource SoftBlue}" BorderThickness="1" CornerRadius="10" Padding="20,18" Margin="0,0,0,14">
                  <StackPanel><TextBlock Text="6. 설치 확인" FontWeight="Bold" FontSize="16"/><TextBlock Text="2번 버튼 실행 후 OK 15 / FAILED 0이 보이면 강의 환경 준비가 끝난 것입니다." Foreground="{StaticResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/></StackPanel>
                </Border>
              </UniformGrid>

              <Border Background="{StaticResource Black}" CornerRadius="10" Padding="22,18" Margin="0,4,0,0">
                <TextBlock Text="수업 중에는 Stability Matrix나 ComfyUI Manager에서 전체 업데이트를 누르지 않습니다. 이 도구는 최신 환경이 아니라 강의 당시 환경을 재현하기 위한 도구입니다." Foreground="#EAF3FF" TextWrapping="Wrap" LineHeight="22"/>
              </Border>
            </StackPanel>
          </ScrollViewer>
        </Grid>
      </Grid>
    </Grid>
  </Border>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$Window = [Windows.Markup.XamlReader]::Load($reader)

function Get-Control([string]$Name) {
    $Window.FindName($Name)
}

$Nav0 = Get-Control "Nav0"
$Nav1 = Get-Control "Nav1"
$Nav2 = Get-Control "Nav2"
$ReturnNav = Get-Control "ReturnNav"
$InstallView = Get-Control "InstallView"
$GuideView = Get-Control "GuideView"
$MainTitle = Get-Control "MainTitle"
$MainCopy = Get-Control "MainCopy"
$StepLabel = Get-Control "StepLabel"
$ActionTitle = Get-Control "ActionTitle"
$ActionCopy = Get-Control "ActionCopy"
$RunButton = Get-Control "RunButton"
$GuideButton = Get-Control "GuideButton"
$BackButton = Get-Control "BackButton"
$LogBox = Get-Control "LogBox"
$DriveBox = Get-Control "DriveBox"
$InstallPathText = Get-Control "InstallPathText"
$TopBar = Get-Control "TopBar"
$MinButton = Get-Control "MinButton"
$CloseButton = Get-Control "CloseButton"

function Get-FixedDrives {
    $drives = [System.IO.DriveInfo]::GetDrives() |
        Where-Object { $_.DriveType -eq [System.IO.DriveType]::Fixed -and $_.IsReady } |
        ForEach-Object { $_.Name.Substring(0, 2).ToUpperInvariant() }
    if (-not $drives -or $drives.Count -eq 0) {
        $drives = @($env:SystemDrive.ToUpperInvariant())
    }
    return @($drives | Select-Object -Unique)
}

function Get-InstallRoot {
    $drive = [string]$DriveBox.SelectedItem
    if ([string]::IsNullOrWhiteSpace($drive)) { $drive = $env:SystemDrive }
    return ("{0}\SM" -f $drive.TrimEnd('\'))
}

function Get-ComfyRoot {
    return (Join-Path (Get-InstallRoot) "Data\Packages\ComfyUI")
}

function Update-InstallPath {
    $InstallPathText.Text = "설치 위치: {0}" -f (Get-InstallRoot)
}

function Quote-Arg([string]$Value) {
    return '"' + ($Value -replace '"', '\"') + '"'
}

function Quote-PsSingle([string]$Value) {
    return "'" + ($Value -replace "'", "''") + "'"
}

function Format-PsArg([string]$Value) {
    if ($Value.StartsWith("-")) { return $Value }
    return (Quote-PsSingle $Value)
}

function Add-Log([string]$Text) {
    if ([string]::IsNullOrEmpty($Text)) { return }
    $LogBox.AppendText($Text)
    $LogBox.ScrollToEnd()
}

function Write-LauncherLog([string]$Message) {
    try {
        Add-Content -LiteralPath $LauncherLog -Encoding UTF8 -Value ("[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message)
    } catch {}
}

function Set-RunningState([bool]$Running) {
    $RunButton.IsEnabled = -not $Running
    $GuideButton.IsEnabled = -not $Running
    $DriveBox.IsEnabled = -not $Running
    $Nav0.IsEnabled = -not $Running
    $Nav1.IsEnabled = -not $Running
    $Nav2.IsEnabled = -not $Running
}

function Show-Install {
    $InstallView.Visibility = "Visible"
    $GuideView.Visibility = "Collapsed"
    $ReturnNav.Visibility = "Collapsed"
}

function Show-Guide {
    $InstallView.Visibility = "Collapsed"
    $GuideView.Visibility = "Visible"
    $ReturnNav.Visibility = "Visible"
    foreach ($nav in @($Nav0, $Nav1, $Nav2)) {
        $nav.Background = [System.Windows.Media.Brushes]::White
        $nav.BorderThickness = "1"
    }
}

function Set-Step([int]$Index) {
    $script:CurrentStep = $Index
    $step = $Steps[$Index]
    $MainTitle.Text = $step.Title
    $MainCopy.Text = $step.Copy
    $StepLabel.Text = $step.Eyebrow
    $ActionTitle.Text = $step.Action
    $ActionCopy.Text = $step.ActionCopy
    $RunButton.Content = $step.Button
    $LogBox.Text = $step.Ready + "`r`n"
    Update-InstallPath

    foreach ($nav in @($Nav0, $Nav1, $Nav2)) {
        $nav.Background = [System.Windows.Media.Brushes]::White
        $nav.BorderThickness = "1"
    }
    $selected = @($Nav0, $Nav1, $Nav2)[$Index]
    $selected.Background = (New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb(234,243,255)))
    $selected.BorderThickness = "2"
    Show-Install
}

function Stop-LogTimer {
    if ($script:LogTimer) {
        try { $script:LogTimer.Stop() } catch {}
        $script:LogTimer = $null
    }
}

function Start-LogTimer {
    Stop-LogTimer
    $script:LogTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:LogTimer.Interval = [TimeSpan]::FromMilliseconds(500)
    $script:LogTimer.Add_Tick({
        try {
            if ($script:RunLogPath -and (Test-Path -LiteralPath $script:RunLogPath)) {
                $text = Get-Content -LiteralPath $script:RunLogPath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                if ($null -ne $text -and $LogBox.Text -ne $text) {
                    $LogBox.Text = $text
                    $LogBox.ScrollToEnd()
                }
            }
            if ($script:RunningProcess -and $script:RunningProcess.HasExited) {
                $exitCode = $script:RunningProcess.ExitCode
                Stop-LogTimer
                if ($script:RunLogPath -and (Test-Path -LiteralPath $script:RunLogPath)) {
                    $text = Get-Content -LiteralPath $script:RunLogPath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                    if ($null -ne $text) {
                        $LogBox.Text = $text
                        $LogBox.ScrollToEnd()
                    }
                }
                Add-Log ("`r`n> 작업 종료. exit code: {0}`r`n" -f $exitCode)
                Write-LauncherLog ("process exited. code={0}" -f $exitCode)
                Set-RunningState $false
            }
        } catch {
            Write-LauncherLog ("timer error: {0}" -f $_.Exception.Message)
        }
    })
    $script:LogTimer.Start()
}

function Start-Step {
    try {
        if ($script:RunningProcess -and -not $script:RunningProcess.HasExited) {
            [System.Windows.MessageBox]::Show("이미 실행 중입니다. 현재 작업이 끝난 뒤 다시 실행하세요.", "실행 중") | Out-Null
            return
        }

        $step = $Steps[$script:CurrentStep]
        $scriptPath = Join-Path $ToolRoot $step.Script
        if (-not (Test-Path -LiteralPath $scriptPath)) {
            $LogBox.Text = "> 파일을 찾을 수 없습니다.`r`n> $scriptPath`r`n"
            [System.Windows.MessageBox]::Show("실행 파일을 찾을 수 없습니다.`n$scriptPath", "오류") | Out-Null
            return
        }

        $LogBox.Text = "> 실행: $($step.Script)`r`n> 이 창 안에 로그를 표시합니다.`r`n`r`n"
        Set-RunningState $true

        $stepArgs = @($step.Args)
        if ($script:CurrentStep -eq 0) {
            $stepArgs += @("-InstallDir", (Get-InstallRoot))
        } elseif ($script:CurrentStep -in @(1, 2)) {
            $stepArgs += @("-ComfyRoot", (Get-ComfyRoot))
        }

        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $script:RunLogPath = Join-Path $LogDir ("launcher_run_step{0}_{1}.log" -f $script:CurrentStep, $stamp)
        $invocation = "& " + (Quote-PsSingle $scriptPath) + " " + (($stepArgs | ForEach-Object { Format-PsArg ([string]$_) }) -join " ") + " *>&1 | Tee-Object -FilePath " + (Quote-PsSingle $script:RunLogPath)
        Write-LauncherLog ("starting step={0}; command={1}" -f $script:CurrentStep, $invocation)

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -Command " + (Quote-Arg $invocation)
        $psi.WorkingDirectory = $ToolRoot
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true

        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        $script:RunningProcess = $proc
        [void]$proc.Start()
        Start-LogTimer
    } catch {
        Stop-LogTimer
        Set-RunningState $false
        Write-LauncherLog ("start-step error: {0}" -f $_.Exception.ToString())
        Add-Log ("[ERR] 실행 실패: {0}`r`n" -f $_.Exception.Message)
    }
}

$Nav0.Add_MouseLeftButtonUp({ Set-Step 0 })
$Nav1.Add_MouseLeftButtonUp({ Set-Step 1 })
$Nav2.Add_MouseLeftButtonUp({ Set-Step 2 })
$ReturnNav.Add_MouseLeftButtonUp({ Set-Step $script:CurrentStep })
$RunButton.Add_Click({ try { Start-Step } catch { Write-LauncherLog ("button error: {0}" -f $_.Exception.ToString()); Add-Log ("[ERR] 버튼 실행 오류: {0}`r`n" -f $_.Exception.Message); Set-RunningState $false } })
$GuideButton.Add_Click({ Show-Guide })
$BackButton.Add_Click({ Set-Step $script:CurrentStep })
$DriveBox.Add_SelectionChanged({ Update-InstallPath })
$MinButton.Add_MouseLeftButtonUp({ $Window.WindowState = "Minimized" })
$CloseButton.Add_MouseLeftButtonUp({ $Window.Close() })
$TopBar.Add_MouseLeftButtonDown({
    param($sender, $eventArgs)
    if ($eventArgs.OriginalSource -eq $MinButton -or $eventArgs.OriginalSource -eq $CloseButton) { return }
    if ($eventArgs.ChangedButton -eq [System.Windows.Input.MouseButton]::Left) {
        try { $Window.DragMove() } catch {}
    }
})

$Window.Dispatcher.add_UnhandledException({
    param($sender, $eventArgs)
    try {
        Add-Log ("[ERR] 런처 오류: {0}`r`n" -f $eventArgs.Exception.Message)
        $eventArgs.Handled = $true
        Set-RunningState $false
    } catch {}
})

$Window.Add_Closing({
    if ($script:RunningProcess -and -not $script:RunningProcess.HasExited) {
        $result = [System.Windows.MessageBox]::Show("작업이 아직 실행 중입니다. 창을 닫을까요?", "실행 중", "YesNo", "Warning")
        if ($result -ne "Yes") { $_.Cancel = $true }
    }
})

$fixedDrives = Get-FixedDrives
foreach ($drive in $fixedDrives) { [void]$DriveBox.Items.Add($drive) }
$preferredDrive = if ($fixedDrives -contains "D:") { "D:" } elseif ($fixedDrives -contains $env:SystemDrive.ToUpperInvariant()) { $env:SystemDrive.ToUpperInvariant() } else { $fixedDrives[0] }
$DriveBox.SelectedItem = $preferredDrive
Set-Step 0
[void]$Window.ShowDialog()
