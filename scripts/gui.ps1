# gui.ps1
# claude-code-alert WPF Settings GUI with bilingual support (zh/en).
# Usage: powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -File gui.ps1

# Ensure STA mode for WPF
if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne [System.Threading.ApartmentState]::STA) {
    $myPath = $MyInvocation.MyCommand.Path
    if (-not $myPath) { $myPath = $PSCommandPath }
    $argList = "-STA", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $myPath
    Start-Process -FilePath 'powershell.exe' -Wait -ArgumentList $argList
    exit
}

# Single-instance mutex
$mutexName = "Global\ClaudeCodeAlertGUI_v2"
$mutex = $null
try {
    Add-Type -AssemblyName System.Windows.Forms
    $mutex = [System.Threading.Mutex]::new($true, $mutexName, [ref]$false)
    if (-not $mutex.WaitOne(0, $false)) {
        [System.Windows.Forms.MessageBox]::Show("Claude Code Alert settings is already open.", "Info")
        exit
    }
} catch { }

# Global error trap
trap {
    $msg = "GUI Error: $($_.Exception.Message)`n`n$($_.ScriptStackTrace)"
    Write-Host $msg
    try { [System.Windows.Forms.MessageBox]::Show($msg, "Claude Code Alert - Error") } catch { }
    if ($mutex) { try { $mutex.ReleaseMutex(); $mutex.Close() } catch { } }
    exit 1
}

# Explicitly load assemblies
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

# Resolve plugin root
$pluginRoot = $env:CLAUDE_PLUGIN_ROOT
if (-not $pluginRoot) { $pluginRoot = Split-Path -Parent $PSScriptRoot }

# Load config and locales
. "$PSScriptRoot/config.ps1"
$cfg = Get-AlertConfig

# Load locales from JSON (UTF-8 safe)
$localesJson = Join-Path $PSScriptRoot 'locales.json'
$LocaleData = @{}
if (Test-Path $localesJson) {
    try {
        $rawJson = [System.IO.File]::ReadAllText($localesJson, [System.Text.UTF8Encoding]::new($false))
        $LocaleData = $rawJson | ConvertFrom-Json
    } catch { }
}
# Fallback: built-in minimal en locale
if (-not $LocaleData -or -not $LocaleData.PSObject.Properties['en']) {
    $LocaleData = [PSCustomObject]@{
        en = [PSCustomObject]@{ title = 'Claude Code Alert - Settings'; volume = 'Volume'; eventSounds = 'Event Sounds'; permission = 'Permission'; permissionTip = ''; complete = 'Complete'; completeTip = ''; error = 'Error'; errorTip = ''; idle = 'Idle'; idleTip = ''; stuck = 'Stuck'; stuckTip = ''; browse = 'Browse'; test = 'Test'; watchdog = 'Watchdog'; watchdogEnable = 'Enable Watchdog'; threshold = 'Threshold:'; scope = 'Scope'; scopeGlobal = 'Global - all Claude Code sessions'; scopeProject = 'Current Project only'; scopeDisable = 'Disable (mute everything)'; project = 'Project:'; detect = 'Detect'; restoreDefaults = 'Restore Defaults'; cancel = 'Cancel'; save = 'Save'; alreadyOpen = 'Settings already open.'; soundNotFound = 'Sound file not found:'; missingProject = 'Please enter a project path.'; saved = 'Saved to:'; saveHint = 'Run /reload-plugins to apply.'; defaultsRestored = 'Defaults restored.'; configSource = 'Config:'; defaults = '(defaults)'; language = 'Language'; langName = 'English' }
    }
}
function Get-Locale($lang) {
    if ($LocaleData.PSObject.Properties[$lang]) { return $LocaleData.$lang }
    return $LocaleData.en
}
function Get-SystemLanguage {
    try { if ([System.Globalization.CultureInfo]::CurrentUICulture.Name -match '^zh') { return "zh" } } catch { }
    return "en"
}

# Determine language: config > system > en
$lang = "en"
if ($cfg._source -ne "defaults") {
    $rawCfgFile = $cfg._source
    try {
        $raw = Get-Content $rawCfgFile -Raw | ConvertFrom-Json
        if ($raw.PSObject.Properties['language'] -and $raw.language -in @("zh","en")) {
            $lang = $raw.language
        }
    } catch { }
}
if ($lang -eq "en") { $lang = Get-SystemLanguage }
$loc = Get-Locale $lang

# ===== XAML Layout =====
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Claude Code Alert" Width="580" FontFamily="Segoe UI, Microsoft YaHei UI"
        ResizeMode="NoResize" WindowStartupLocation="CenterScreen" Background='#F3F3F3'
        SizeToContent="Height">
  <Window.Resources>
    <SolidColorBrush x:Key='Accent' Color='#0F6CBD'/>
    <SolidColorBrush x:Key='AccentHover' Color='#115EA3'/>
    <SolidColorBrush x:Key='PermissionColor' Color='#0F6CBD'/>
    <SolidColorBrush x:Key='CompleteColor' Color='#13A10E'/>
    <SolidColorBrush x:Key='ErrorColor' Color='#D13438'/>
    <SolidColorBrush x:Key='IdleColor' Color='#F7630C'/>
    <SolidColorBrush x:Key='StuckColor' Color='#8B5CF6'/>
    <SolidColorBrush x:Key='TextPrimary' Color='#1A1A1A'/>
    <SolidColorBrush x:Key='TextSecondary' Color='#605E5C'/>
    <SolidColorBrush x:Key='BorderSoft' Color='#E3E3E3'/>
    <SolidColorBrush x:Key='CardBg' Color='#FFFFFF'/>
    <SolidColorBrush x:Key='PageBg' Color='#F3F3F3'/>
    <SolidColorBrush x:Key='TrackBg' Color='#D9D9D9'/>

    <Style TargetType='GroupBox'>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='GroupBox'>
            <Border Background='{StaticResource CardBg}' BorderBrush='{StaticResource BorderSoft}' BorderThickness='1' CornerRadius='16' Padding='12' Margin='0,0,0,8'>
              <StackPanel>
                <ContentPresenter ContentSource='Header' Margin='0,0,0,8'
                  TextElement.FontSize='14' TextElement.FontWeight='SemiBold'
                  TextElement.Foreground='{StaticResource TextPrimary}'>
                  <ContentPresenter.Style>
                    <Style TargetType='ContentPresenter'>
                      <Setter Property='Visibility' Value='Visible'/>
                      <Style.Triggers>
                        <DataTrigger Binding='{Binding Header, RelativeSource={RelativeSource TemplatedParent}}' Value=''>
                          <Setter Property='Visibility' Value='Collapsed'/>
                        </DataTrigger>
                      </Style.Triggers>
                    </Style>
                  </ContentPresenter.Style>
                </ContentPresenter>
                <ContentPresenter ContentSource='Content'/>
              </StackPanel>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType='Label'>
      <Setter Property='Foreground' Value='{StaticResource TextPrimary}'/>
      <Setter Property='FontSize' Value='13'/>
      <Setter Property='VerticalAlignment' Value='Center'/>
    </Style>

    <Style TargetType='TextBox'>
      <Setter Property='Background' Value='#FFFFFF'/>
      <Setter Property='BorderBrush' Value='{StaticResource BorderSoft}'/>
      <Setter Property='BorderThickness' Value='1'/>
      <Setter Property='Padding' Value='8,5'/>
      <Setter Property='FontSize' Value='12'/>
      <Setter Property='Foreground' Value='{StaticResource TextPrimary}'/>
      <Setter Property='VerticalContentAlignment' Value='Center'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='TextBox'>
            <Border x:Name='txtBorder' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' CornerRadius='8'>
              <ScrollViewer Margin='{TemplateBinding Padding}' x:Name='PART_ContentHost'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsEnabled' Value='False'>
                <Setter TargetName='txtBorder' Property='Opacity' Value='0.55'/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType='Button'>
      <Setter Property='Background' Value='#FAFAFA'/>
      <Setter Property='Foreground' Value='#555555'/>
      <Setter Property='BorderBrush' Value='#E0E0E0'/>
      <Setter Property='BorderThickness' Value='1'/>
      <Setter Property='FontSize' Value='12'/>
      <Setter Property='MinHeight' Value='28'/>
      <Setter Property='Padding' Value='10,4'/>
      <Setter Property='Cursor' Value='Hand'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='Button'>
            <Border x:Name='btnBorder' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' CornerRadius='6'>
              <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center' Margin='{TemplateBinding Padding}'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsMouseOver' Value='True'>
                <Setter TargetName='btnBorder' Property='Background' Value='#F0F0F0'/>
                <Setter TargetName='btnBorder' Property='BorderBrush' Value='#D0D0D0'/>
              </Trigger>
              <Trigger Property='IsPressed' Value='True'>
                <Setter TargetName='btnBorder' Property='Background' Value='#E5E5E5'/>
              </Trigger>
              <Trigger Property='IsEnabled' Value='False'>
                <Setter TargetName='btnBorder' Property='Opacity' Value='0.5'/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key='PrimaryBtn' TargetType='Button' BasedOn='{StaticResource {x:Type Button}}'>
      <Setter Property='Background' Value='{StaticResource Accent}'/>
      <Setter Property='Foreground' Value='White'/>
      <Setter Property='BorderThickness' Value='0'/>
      <Setter Property='MinHeight' Value='28'/>
      <Setter Property='Padding' Value='14,6'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='Button'>
            <Border x:Name='btnBorder' Background='{TemplateBinding Background}' CornerRadius='6'>
              <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center' Margin='{TemplateBinding Padding}'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsMouseOver' Value='True'>
                <Setter TargetName='btnBorder' Property='Background' Value='{StaticResource AccentHover}'/>
              </Trigger>
              <Trigger Property='IsPressed' Value='True'>
                <Setter TargetName='btnBorder' Property='Background' Value='#0C63A8'/>
              </Trigger>
              <Trigger Property='IsEnabled' Value='False'>
                <Setter TargetName='btnBorder' Property='Opacity' Value='0.5'/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType='CheckBox'>
      <Setter Property='VerticalAlignment' Value='Center'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='CheckBox'>
            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width='Auto'/>
                <ColumnDefinition Width='Auto'/>
              </Grid.ColumnDefinitions>
              <Grid Grid.Column='0' Width='40' Height='22'>
                <Border x:Name='track' CornerRadius='11' Background='{StaticResource TrackBg}' BorderBrush='#C8C8C8' BorderThickness='1'/>
                <Border x:Name='knob' Width='18' Height='18' CornerRadius='9' Background='White' BorderBrush='#00000022' BorderThickness='1' HorizontalAlignment='Left' VerticalAlignment='Center' Margin='2,0,0,0'/>
              </Grid>
              <ContentPresenter Grid.Column='1' Content='{TemplateBinding Content}' VerticalAlignment='Center' Margin='12,0,0,0'/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property='IsChecked' Value='True'>
                <Setter TargetName='track' Property='Background' Value='{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}'/>
                <Setter TargetName='track' Property='BorderBrush' Value='{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}'/>
                <Setter TargetName='knob' Property='HorizontalAlignment' Value='Right'/>
                <Setter TargetName='knob' Property='Margin' Value='0,0,2,0'/>
              </Trigger>
              <Trigger Property='IsEnabled' Value='False'>
                <Setter TargetName='track' Property='Opacity' Value='0.5'/>
                <Setter TargetName='knob' Property='Opacity' Value='0.6'/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType='RadioButton'>
      <Setter Property='Foreground' Value='{StaticResource TextPrimary}'/>
      <Setter Property='FontSize' Value='13'/>
      <Setter Property='VerticalAlignment' Value='Center'/>
      <Setter Property='Margin' Value='0,6'/>
    </Style>

    <Style TargetType='Slider'>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='Slider'>
            <Grid>
              <Border Height='6' CornerRadius='3' Background='{StaticResource TrackBg}' VerticalAlignment='Center'/>
              <Track x:Name='PART_Track' VerticalAlignment='Center'>
                <Track.DecreaseRepeatButton>
                  <RepeatButton Style='{x:Null}' Background='{StaticResource Accent}' BorderThickness='0' Padding='0' Margin='0' Height='6' Focusable='False' IsTabStop='False' VerticalAlignment='Center'>
                    <RepeatButton.Template>
                      <ControlTemplate TargetType='RepeatButton'>
                        <Border Background='{TemplateBinding Background}' CornerRadius='3,0,0,3' Height='{TemplateBinding Height}'/>
                      </ControlTemplate>
                    </RepeatButton.Template>
                  </RepeatButton>
                </Track.DecreaseRepeatButton>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Style='{x:Null}' Background='Transparent' BorderThickness='0' Padding='0' Margin='0' Height='6' Focusable='False' IsTabStop='False' VerticalAlignment='Center'>
                    <RepeatButton.Template>
                      <ControlTemplate TargetType='RepeatButton'>
                        <Border Background='{TemplateBinding Background}' CornerRadius='0,3,3,0' Height='{TemplateBinding Height}'/>
                      </ControlTemplate>
                    </RepeatButton.Template>
                  </RepeatButton>
                </Track.IncreaseRepeatButton>
                <Track.Thumb>
                  <Thumb Width='18' Height='18'>
                    <Thumb.Template>
                      <ControlTemplate>
                        <Ellipse Fill='{StaticResource Accent}' Stroke='White' StrokeThickness='2'/>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

        <Style TargetType='ComboBox'>
      <Setter Property='FontSize' Value='12'/>
      <Setter Property='Height' Value='32'/>
      <Setter Property='Padding' Value='11,4'/>
      <Setter Property='VerticalContentAlignment' Value='Center'/>
      <Setter Property='Foreground' Value='{StaticResource TextPrimary}'/>
      <Setter Property='Background' Value='{StaticResource CardBg}'/>
      <Setter Property='BorderBrush' Value='#D1D1D1'/>
      <Setter Property='BorderThickness' Value='1'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='ComboBox'>
            <Grid>
              <Border x:Name='border' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='{TemplateBinding BorderThickness}' CornerRadius='4'>
                <ToggleButton x:Name='toggle' Background='Transparent' BorderThickness='0' Padding='0' HorizontalAlignment='Stretch' VerticalAlignment='Stretch' Focusable='False' IsChecked='{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}' ClickMode='Press'>
                  <ToggleButton.Template>
                    <ControlTemplate TargetType='ToggleButton'>
                      <ContentPresenter HorizontalAlignment='Stretch' VerticalAlignment='Stretch'/>
                    </ControlTemplate>
                  </ToggleButton.Template>
                  <Grid>
                    <ContentPresenter x:Name='contentSite' Content='{TemplateBinding SelectionBoxItem}' ContentTemplate='{TemplateBinding SelectionBoxItemTemplate}' HorizontalAlignment='Left' VerticalAlignment='Center' Margin='{TemplateBinding Padding}'/>
                    <Path Data='M 0 0 L 4 4 L 8 0' Stroke='#6E6E6E' StrokeThickness='1.5' HorizontalAlignment='Right' VerticalAlignment='Center' Margin='0,0,8,0'/>
                  </Grid>
                </ToggleButton>
              </Border>
              <Popup x:Name='popup' Placement='Bottom' MinWidth='{TemplateBinding ActualWidth}' IsOpen='{TemplateBinding IsDropDownOpen}' AllowsTransparency='True' Focusable='False' PopupAnimation='Slide'>
                <Border Background='{StaticResource CardBg}' BorderBrush='{StaticResource BorderSoft}' BorderThickness='1' CornerRadius='4' Margin='0,2,0,0' Padding='0,2'>
                  <ScrollViewer MaxHeight='200'>
                    <ItemsPresenter/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
            <ControlTemplate.Triggers>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType='ComboBoxItem'>
      <Setter Property='Padding' Value='8,5'/>
      <Setter Property='Background' Value='Transparent'/>
      <Setter Property='HorizontalContentAlignment' Value='Left'/>
      <Setter Property='VerticalContentAlignment' Value='Center'/>
      <Setter Property='Template'>
        <Setter.Value>
          <ControlTemplate TargetType='ComboBoxItem'>
            <Border x:Name='bg' Background='{TemplateBinding Background}' Padding='{TemplateBinding Padding}'>
              <ContentPresenter HorizontalAlignment='{TemplateBinding HorizontalContentAlignment}' VerticalAlignment='{TemplateBinding VerticalContentAlignment}'/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property='IsMouseOver' Value='True'>
                <Setter TargetName='bg' Property='Background' Value='#E6F0FA'/>
              </Trigger>
              <Trigger Property='IsSelected' Value='True'>
                <Setter TargetName='bg' Property='Background' Value='#DCEBFC'/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType='TextBlock'>
      <Setter Property='Foreground' Value='{StaticResource TextSecondary}'/>
      <Setter Property='FontSize' Value='12'/>
    </Style>
  </Window.Resources>
  <StackPanel Margin="16,12,16,12">

      <!-- Title + Language -->
      <Grid Margin="0,0,0,18">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <Label Content="Claude Code Alert" FontSize="22" FontWeight="SemiBold" Foreground="{StaticResource TextPrimary}" VerticalAlignment="Center"/>
        <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
          <Label x:Name="lblLanguage" Content="Language" FontSize="12" Foreground="{StaticResource TextSecondary}" VerticalAlignment="Center" Margin="0,0,8,0"/>
          <ComboBox x:Name="cmbLanguage" Width="104" SelectedIndex="0" FontSize="12" VerticalContentAlignment="Center"/>
        </StackPanel>
      </Grid>

      <!-- Plugin On/Off -->
      <Grid Margin="0,0,0,12">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="14"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <Ellipse x:Name="elpPluginState" Grid.Column="0" Width="12" Height="12" Fill="#34C759" VerticalAlignment="Center"/>
        <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,0,0">
          <TextBlock x:Name="lblPluginState" Text="Plugin: Enabled" FontWeight="SemiBold" FontSize="13" Foreground="{StaticResource TextPrimary}"/>
          <TextBlock x:Name="lblPluginHint" Text="Click to mute all alerts immediately" FontSize="11" Foreground="{StaticResource TextSecondary}" Margin="0,2,0,0"/>
        </StackPanel>
        <Button Grid.Column="2" x:Name="btnTogglePlugin" Content="Disable" MinWidth="110" Height="32" FontSize="13"/>
      </Grid>

      <!-- Volume -->
      <GroupBox x:Name="gbVolume" Header="" Padding="12" Margin="0,0,0,8">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="58"/>
          </Grid.ColumnDefinitions>
          <Label x:Name="lblVolumeLabel" Grid.Column="0" Content="Volume" VerticalAlignment="Center"
                 FontWeight="SemiBold" Margin="0,0,14,0"/>
          <Slider x:Name="sldVolume" Grid.Column="1" Minimum="0" Maximum="100" Value="80"
                  TickFrequency="5" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
          <Label x:Name="lblVolume" Grid.Column="2" Content="80%" HorizontalAlignment="Right"
                 VerticalAlignment="Center" FontSize="13" FontWeight="SemiBold" Margin="0,0,4,0"/>
        </Grid>
      </GroupBox>

      <!-- Event Sounds -->
      <GroupBox x:Name="gbEvents" Header="Event Sounds" Padding="12" Margin="0,0,0,8">
        <StackPanel Grid.IsSharedSizeScope="True">
          <!-- Row: Permission -->
          <Grid Margin="0,2">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="24"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto" SharedSizeGroup="EventLabelCol"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Border Grid.Column="0" Width="18" Height="18" CornerRadius="6" Background="#378ADD" VerticalAlignment="Center">
              <TextBlock Text="?" Foreground="White" FontWeight="Bold" FontSize="11" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <CheckBox x:Name="chkPermission" Grid.Column="1" IsChecked="True" VerticalAlignment="Center" Margin="4,0,4,0" Tag='{StaticResource PermissionColor}'/>
            <Label x:Name="lblPermission" Grid.Column="2" Content="Permission" VerticalAlignment="Center" Padding="0" Margin="0,0,16,0"/>
            <TextBox x:Name="txtPermission" Grid.Column="3" VerticalAlignment="Center" Margin="0"/>
            <Button x:Name="btnBrowsePermission" Grid.Column="4" Content="Browse" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="8,0,0,0" FontSize="11"/>
            <Button x:Name="btnTestPermission" Grid.Column="5" Content="Test" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="4,0,0,0" FontSize="11"/>
          </Grid>
          <!-- Row: Complete -->
          <Grid Margin="0,2">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="24"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto" SharedSizeGroup="EventLabelCol"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Border Grid.Column="0" Width="18" Height="18" CornerRadius="6" Background="#34C759" VerticalAlignment="Center">
              <TextBlock Text="&#10003;" Foreground="White" FontWeight="Bold" FontSize="11" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <CheckBox x:Name="chkComplete" Grid.Column="1" IsChecked="True" VerticalAlignment="Center" Margin="4,0,4,0" Tag='{StaticResource CompleteColor}'/>
            <Label x:Name="lblComplete" Grid.Column="2" Content="Complete" VerticalAlignment="Center" Padding="0" Margin="0,0,16,0"/>
            <TextBox x:Name="txtComplete" Grid.Column="3" VerticalAlignment="Center" Margin="0"/>
            <Button x:Name="btnBrowseComplete" Grid.Column="4" Content="Browse" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="8,0,0,0" FontSize="11"/>
            <Button x:Name="btnTestComplete" Grid.Column="5" Content="Test" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="4,0,0,0" FontSize="11"/>
          </Grid>
          <!-- Row: Error -->
          <Grid Margin="0,2">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="24"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto" SharedSizeGroup="EventLabelCol"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Border Grid.Column="0" Width="18" Height="18" CornerRadius="6" Background="#FF3B30" VerticalAlignment="Center">
              <TextBlock Text="&#215;" Foreground="White" FontWeight="Bold" FontSize="11" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <CheckBox x:Name="chkError" Grid.Column="1" IsChecked="True" VerticalAlignment="Center" Margin="4,0,4,0" Tag='{StaticResource ErrorColor}'/>
            <Label x:Name="lblError" Grid.Column="2" Content="Error" VerticalAlignment="Center" Padding="0" Margin="0,0,16,0"/>
            <TextBox x:Name="txtError" Grid.Column="3" VerticalAlignment="Center" Margin="0"/>
            <Button x:Name="btnBrowseError" Grid.Column="4" Content="Browse" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="8,0,0,0" FontSize="11"/>
            <Button x:Name="btnTestError" Grid.Column="5" Content="Test" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="4,0,0,0" FontSize="11"/>
          </Grid>
          <!-- Row: Idle -->
          <Grid Margin="0,2">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="24"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto" SharedSizeGroup="EventLabelCol"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Border Grid.Column="0" Width="18" Height="18" CornerRadius="6" Background="#FF9500" VerticalAlignment="Center">
              <TextBlock Text="z" Foreground="White" FontWeight="Bold" FontSize="11" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <CheckBox x:Name="chkIdle" Grid.Column="1" IsChecked="True" VerticalAlignment="Center" Margin="4,0,4,0" Tag='{StaticResource IdleColor}'/>
            <Label x:Name="lblIdle" Grid.Column="2" Content="Idle" VerticalAlignment="Center" Padding="0" Margin="0,0,16,0"/>
            <TextBox x:Name="txtIdle" Grid.Column="3" VerticalAlignment="Center" Margin="0"/>
            <Button x:Name="btnBrowseIdle" Grid.Column="4" Content="Browse" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="8,0,0,0" FontSize="11"/>
            <Button x:Name="btnTestIdle" Grid.Column="5" Content="Test" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="4,0,0,0" FontSize="11"/>
          </Grid>
          <!-- Row: Stuck -->
          <Grid Margin="0,2">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="24"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto" SharedSizeGroup="EventLabelCol"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Border Grid.Column="0" Width="18" Height="18" CornerRadius="6" Background="#AF52DE" VerticalAlignment="Center">
              <TextBlock Text="!" Foreground="White" FontWeight="Bold" FontSize="11" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <CheckBox x:Name="chkStuck" Grid.Column="1" IsChecked="True" VerticalAlignment="Center" Margin="4,0,4,0" Tag='{StaticResource StuckColor}'/>
            <Label x:Name="lblStuck" Grid.Column="2" Content="Stuck" VerticalAlignment="Center" Padding="0" Margin="0,0,16,0"/>
            <TextBox x:Name="txtStuck" Grid.Column="3" VerticalAlignment="Center" Margin="0"/>
            <Button x:Name="btnBrowseStuck" Grid.Column="4" Content="Browse" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="8,0,0,0" FontSize="11"/>
            <Button x:Name="btnTestStuck" Grid.Column="5" Content="Test" Width="56" Height="24" MinHeight="24" Padding="4,0" Margin="4,0,0,0" FontSize="11"/>
          </Grid>
        </StackPanel>
      </GroupBox>

      <!-- Watchdog -->
      <GroupBox x:Name="gbWatchdog" Header="" Padding="12" Margin="0,0,0,8">
        <StackPanel>
          <CheckBox x:Name="chkWatchdog" Content="Enable Watchdog" IsChecked="True" Margin="0,0,0,8" Tag='{StaticResource Accent}'/>
          <Grid>
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="60"/>
            </Grid.ColumnDefinitions>
            <Label x:Name="lblThresholdLabel" Grid.Column="0" Content="Threshold:" VerticalAlignment="Center" Margin="0,0,14,0"/>
            <Slider x:Name="sldThreshold" Grid.Column="1" Minimum="30" Maximum="600"
                    Value="180" TickFrequency="30" VerticalAlignment="Center"/>
            <Label x:Name="lblThreshold" Grid.Column="2" Content="180s" HorizontalAlignment="Right"
                   VerticalAlignment="Center" FontWeight="Bold"/>
          </Grid>
        </StackPanel>
      </GroupBox>

      <!-- Scope -->
      <GroupBox x:Name="gbScope" Header="Scope" Padding="12" Margin="0,0,0,8">
        <StackPanel>
          <RadioButton x:Name="rbGlobal" Content="Global" GroupName="Scope" IsChecked="True" Margin="0,3"/>
          <Grid Margin="0,3">
            <Grid.ColumnDefinitions>
              <ColumnDefinition Width="Auto"/>
              <ColumnDefinition Width="*"/>
              <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <RadioButton x:Name="rbProject" Grid.Column="0" Content="Current Project only" GroupName="Scope" VerticalAlignment="Center" Margin="0"/>
            <TextBox x:Name="txtProjectPath" Grid.Column="1" VerticalAlignment="Center" Margin="8,0,8,0"/>
            <Button x:Name="btnBrowseProject" Grid.Column="2" Content="Browse" Width="56" Height="24" MinHeight="24" Padding="4,0" FontSize="11"
                    ToolTip="Browse for project folder" VerticalAlignment="Center"/>
          </Grid>
          <RadioButton x:Name="rbDisabled" Content="Disable (mute)" GroupName="Scope" Margin="0,3"/>
        </StackPanel>
      </GroupBox>

      <!-- Config source info -->
      <TextBlock x:Name="tbSource" Text="Config: (defaults)" Foreground="#9A9A9A"
                 FontSize="11" Margin="0,3,0,4" TextWrapping="Wrap"/>

      <!-- Action Buttons -->
      <Grid Margin="0,8,0,0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <Button x:Name="btnDefaults" Grid.Column="1" Content="Restore Defaults" MinWidth="112"/>
        <Button x:Name="btnCancel" Grid.Column="3" Content="Cancel" MinWidth="100" IsCancel="True"/>
        <Button x:Name="btnSave" Grid.Column="5" Content="Save" MinWidth="100" IsDefault="True" Style='{StaticResource PrimaryBtn}'/>
      </Grid>
  </StackPanel>
</Window>
"@

$reader = [System.Xml.XmlNodeReader]::new($xaml)
$Window = [Windows.Markup.XamlReader]::Load($reader)
$reader.Close()

# ===== Resolve all named controls =====
function Get-Ctrl($name) { return $Window.FindName($name) }

$cmbLanguage       = Get-Ctrl 'cmbLanguage'
$lblLanguage       = Get-Ctrl 'lblLanguage'
$gbVolume          = Get-Ctrl 'gbVolume'
$gbEvents          = Get-Ctrl 'gbEvents'
$gbWatchdog        = Get-Ctrl 'gbWatchdog'
$gbScope           = Get-Ctrl 'gbScope'
$sldVolume         = Get-Ctrl 'sldVolume'
$lblVolume         = Get-Ctrl 'lblVolume'
$lblVolumeLabel    = Get-Ctrl 'lblVolumeLabel'
$lblPermission     = Get-Ctrl 'lblPermission'
$chkPermission     = Get-Ctrl 'chkPermission'
$txtPermission     = Get-Ctrl 'txtPermission'
$btnBrowsePermission = Get-Ctrl 'btnBrowsePermission'
$btnTestPermission = Get-Ctrl 'btnTestPermission'
$lblComplete       = Get-Ctrl 'lblComplete'
$chkComplete       = Get-Ctrl 'chkComplete'
$txtComplete       = Get-Ctrl 'txtComplete'
$btnBrowseComplete = Get-Ctrl 'btnBrowseComplete'
$btnTestComplete   = Get-Ctrl 'btnTestComplete'
$lblError          = Get-Ctrl 'lblError'
$chkError          = Get-Ctrl 'chkError'
$txtError          = Get-Ctrl 'txtError'
$btnBrowseError    = Get-Ctrl 'btnBrowseError'
$btnTestError      = Get-Ctrl 'btnTestError'
$lblIdle           = Get-Ctrl 'lblIdle'
$chkIdle           = Get-Ctrl 'chkIdle'
$txtIdle           = Get-Ctrl 'txtIdle'
$btnBrowseIdle     = Get-Ctrl 'btnBrowseIdle'
$btnTestIdle       = Get-Ctrl 'btnTestIdle'
$lblStuck          = Get-Ctrl 'lblStuck'
$chkStuck          = Get-Ctrl 'chkStuck'
$txtStuck          = Get-Ctrl 'txtStuck'
$btnBrowseStuck    = Get-Ctrl 'btnBrowseStuck'
$btnTestStuck      = Get-Ctrl 'btnTestStuck'
$chkWatchdog       = Get-Ctrl 'chkWatchdog'
$lblThresholdLabel = Get-Ctrl 'lblThresholdLabel'
$sldThreshold      = Get-Ctrl 'sldThreshold'
$lblThreshold      = Get-Ctrl 'lblThreshold'
$rbGlobal          = Get-Ctrl 'rbGlobal'
$rbProject         = Get-Ctrl 'rbProject'
$rbDisabled        = Get-Ctrl 'rbDisabled'
$txtProjectPath    = Get-Ctrl 'txtProjectPath'
$btnBrowseProject  = Get-Ctrl 'btnBrowseProject'
$tbSource          = Get-Ctrl 'tbSource'
$btnDefaults       = Get-Ctrl 'btnDefaults'
$btnCancel         = Get-Ctrl 'btnCancel'
$btnSave           = Get-Ctrl 'btnSave'
$btnTogglePlugin   = Get-Ctrl 'btnTogglePlugin'
$elpPluginState    = Get-Ctrl 'elpPluginState'
$lblPluginState    = Get-Ctrl 'lblPluginState'
$lblPluginHint     = Get-Ctrl 'lblPluginHint'

# ===== Apply locale translations =====
function Apply-Locale($loc) {
    $Window.Title = $loc.title
    $gbVolume.Header = ''
    $gbEvents.Header = $loc.eventSounds
    $gbWatchdog.Header = ''
    $gbScope.Header = $loc.scope

    $lblVolumeLabel.Content = $loc.volume
    $lblLanguage.Content = $loc.language + ":"
    $lblPermission.Content = $loc.permission
    $chkPermission.ToolTip = $loc.permissionTip
    $lblComplete.Content = $loc.complete
    $chkComplete.ToolTip = $loc.completeTip
    $lblError.Content = $loc.error
    $chkError.ToolTip = $loc.errorTip
    $lblIdle.Content = $loc.idle
    $chkIdle.ToolTip = $loc.idleTip
    $lblStuck.Content = $loc.stuck
    $chkStuck.ToolTip = $loc.stuckTip

    $btnBrowsePermission.Content = $loc.browse
    $btnBrowseComplete.Content = $loc.browse
    $btnBrowseError.Content = $loc.browse
    $btnBrowseIdle.Content = $loc.browse
    $btnBrowseStuck.Content = $loc.browse
    $btnTestPermission.Content = $loc.test
    $btnTestComplete.Content = $loc.test
    $btnTestError.Content = $loc.test
    $btnTestIdle.Content = $loc.test
    $btnTestStuck.Content = $loc.test

    $chkWatchdog.Content = $loc.watchdogEnable
    $lblThresholdLabel.Content = $loc.threshold

    $rbGlobal.Content = $loc.scopeGlobal
    $rbProject.Content = $loc.scopeProject
    $rbDisabled.Content = $loc.scopeDisable
    $btnBrowseProject.Content = $loc.browse

    $btnDefaults.Content = $loc.restoreDefaults
    $btnCancel.Content = $loc.cancel
    $btnSave.Content = $loc.save

    $tbSource.Text = $loc.configSource + " " + $loc.defaults
}

Apply-Locale $loc

# Populate language dropdown from locale data (avoids XAML/script encoding issues)
$enLocale = Get-Locale "en"
$zhLocale = Get-Locale "zh"

# Populate language dropdown using .NET CultureInfo (no encoding issues)
$null = $cmbLanguage.Items.Add([System.Globalization.CultureInfo]::new("en").NativeName)
$null = $cmbLanguage.Items.Add([System.Globalization.CultureInfo]::new("zh-CN").NativeName)
if ($lang -eq "zh") { $cmbLanguage.SelectedIndex = 1 } else { $cmbLanguage.SelectedIndex = 0 }

# ===== Helpers =====
function Play-SoundAsync($soundPath) {
    if ($soundPath -and (Test-Path $soundPath)) {
        Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File',
            "$PSScriptRoot/play-sound.ps1",
            '-Sound', $soundPath,
            '-Volume', ($sldVolume.Value / 100.0)
        )
    } else {
        [System.Windows.MessageBox]::Show("$($loc.soundNotFound) $soundPath", "Error", "OK", "Warning")
    }
}

function Browse-Sound($textBox) {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = "Audio Files|*.wav;*.mp3|WAV Files|*.wav|MP3 Files|*.mp3|All Files|*.*"
    $dlg.InitialDirectory = Join-Path $pluginRoot 'sounds'
    if ($dlg.ShowDialog() -eq $true) {
        $textBox.Text = $dlg.FileName
    }
}

# ===== Load config into GUI =====
function Load-ConfigToGUI {
    $script:loadingConfig = $true
    $cfg = Get-AlertConfig
    $sldVolume.Value = [math]::Round($cfg.volume * 100)
    $lblVolume.Content = "$([math]::Round($cfg.volume * 100))%"

    $chkPermission.IsChecked = $cfg.events.PermissionRequest.enabled
    $txtPermission.Text = if ($cfg.events.PermissionRequest.sound) { $cfg.events.PermissionRequest.sound } else { "" }
    $chkComplete.IsChecked = $cfg.events.Stop.enabled
    $txtComplete.Text = if ($cfg.events.Stop.sound) { $cfg.events.Stop.sound } else { "" }
    $chkError.IsChecked = $cfg.events.PostToolUseFailure.enabled
    $txtError.Text = if ($cfg.events.PostToolUseFailure.sound) { $cfg.events.PostToolUseFailure.sound } else { "" }
    $chkIdle.IsChecked = $cfg.events.Notification.enabled
    $txtIdle.Text = if ($cfg.events.Notification.sound) { $cfg.events.Notification.sound } else { "" }
    $chkStuck.IsChecked = $cfg.watchdog.enabled
    $txtStuck.Text = if ($cfg.watchdog.sound) { $cfg.watchdog.sound } else { "" }

    $chkWatchdog.IsChecked = $cfg.watchdog.enabled
    $sldThreshold.Value = $cfg.watchdog.thresholdSeconds
    $lblThreshold.Content = "$($cfg.watchdog.thresholdSeconds)s"

    # Scope
    $cfgSrc = $cfg._source
    if ($cfgSrc -eq 'defaults') { $rbGlobal.IsChecked = $true }
    elseif ($cfgSrc -match '\.claude-code-alert') {
        if ($cfgSrc -match '\.claude\\') { $rbGlobal.IsChecked = $true }
        else { $rbProject.IsChecked = $true }
    } else { $rbGlobal.IsChecked = $true }

    # Reflect the live enabled state on the Disable radio (kept in sync with the toggle button)
    if (-not (Get-PluginEnabled)) {
        $rbDisabled.IsChecked = $true
    }

    $projRoot = $env:CLAUDE_PROJECT_ROOT
    if (-not $projRoot) { $projRoot = (Get-Location).Path }
    if (-not $txtProjectPath.Text) { $txtProjectPath.Text = $projRoot }

    $tbSource.Text = "$($loc.configSource) $cfgSrc"
    $script:loadingConfig = $false
}

# ===== Save =====
function Save-ConfigFromGUI {
    $projectPath = $txtProjectPath.Text.Trim()
    if ($rbProject.IsChecked -and -not $projectPath) {
        [System.Windows.MessageBox]::Show($loc.missingProject, "Error", "OK", "Warning")
        return
    }
    $newCfg = @{
        enabled  = -not $rbDisabled.IsChecked
        language = $lang
        volume   = [math]::Round($sldVolume.Value / 100.0, 2)
        events   = @{
            PermissionRequest   = @{ enabled = $chkPermission.IsChecked; sound = $txtPermission.Text.Trim() }
            Stop                = @{ enabled = $chkComplete.IsChecked;   sound = $txtComplete.Text.Trim() }
            PostToolUseFailure  = @{ enabled = $chkError.IsChecked;     sound = $txtError.Text.Trim() }
            Notification        = @{ enabled = $chkIdle.IsChecked;      sound = $txtIdle.Text.Trim() }
        }
        watchdog = @{
            enabled          = $chkWatchdog.IsChecked
            thresholdSeconds = [int]$sldThreshold.Value
            sound            = $txtStuck.Text.Trim()
        }
    }
    if ($rbProject.IsChecked -and $projectPath) {
        $configDir = Join-Path $projectPath '.claude-code-alert'
    } else {
        $configDir = Join-Path $env:USERPROFILE '.claude-code-alert'
    }
    $configPath = Join-Path $configDir 'config.json'
    if (-not (Test-Path $configDir)) { New-Item -ItemType Directory -Force -Path $configDir | Out-Null }
    $newCfg | ConvertTo-Json -Depth 4 | Set-Content -Path $configPath -Encoding UTF8
    $Window.DialogResult = $true
    [System.Windows.MessageBox]::Show("$($loc.saved)`n$configPath`n`n$($loc.saveHint)", "Saved", "OK", "Information")
}

# ===== Restore defaults =====
function Restore-Defaults {
    $sldVolume.Value = 100
    $lblVolume.Content = "100%"
    $ds = Join-Path $pluginRoot 'sounds'
    $chkPermission.IsChecked = $true;  $txtPermission.Text = Join-Path $ds 'permission.wav'
    $chkComplete.IsChecked = $true;    $txtComplete.Text   = Join-Path $ds 'complete.wav'
    $chkError.IsChecked = $true;       $txtError.Text      = Join-Path $ds 'error.wav'
    $chkIdle.IsChecked = $true;        $txtIdle.Text       = Join-Path $ds 'idle.wav'
    $chkStuck.IsChecked = $true;       $txtStuck.Text      = Join-Path $ds 'stuck.wav'
    $chkWatchdog.IsChecked = $true
    $sldThreshold.Value = 180
    $lblThreshold.Content = "180s"
    $rbGlobal.IsChecked = $true
    $genScript = Join-Path $pluginRoot 'scripts/generate-sounds.ps1'
    if (Test-Path $genScript) { try { & $genScript -Force -OutputDir $ds } catch { } }
    [System.Windows.MessageBox]::Show($loc.defaultsRestored, "Defaults Restored", "OK", "Information")
}

# ===== Plugin enable/disable toggle =====
# This is the real master switch: it writes the top-level `enabled` flag in the
# user config (~/.claude-code-alert/config.json). config.ps1 mutes ALL events and
# the watchdog when enabled=false. Disabling also kills any running watchdog
# process for immediate silence; enabling relaunches it for immediate effect.

function Get-ActiveConfigPath {
    # Write to whichever config file is actually in effect (Get-AlertConfig._source),
    # so the toggle always overrides the real active config (plugin-root > project > user).
    $c = Get-AlertConfig
    if ($c._source -and $c._source -ne 'defaults' -and (Test-Path $c._source)) {
        return $c._source
    }
    return Join-Path $env:USERPROFILE '.claude-code-alert/config.json'
}

function Get-PluginEnabled {
    $path = Get-ActiveConfigPath
    if (Test-Path $path) {
        try {
            $j = [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
            if ($j.PSObject.Properties['enabled']) { return [bool]$j.enabled }
        } catch { }
    }
    return $true
}

function Set-PluginEnabled([bool]$enable) {
    $path = Get-ActiveConfigPath
    $dir = Split-Path $path -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $obj = $null
    if (Test-Path $path) {
        try { $obj = [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json } catch { $obj = $null }
    }
    if (-not $obj) { $obj = [PSCustomObject]@{} }
    if ($enable) {
        $obj | Add-Member -NotePropertyName 'enabled' -NotePropertyValue $true -Force
    } else {
        $obj | Add-Member -NotePropertyName 'enabled' -NotePropertyValue $false -Force
    }
    $obj | ConvertTo-Json -Depth 4 | Set-Content -Path $path -Encoding UTF8

    if (-not $enable) {
        # 立即终止看门狗后台进程，确保彻底静音
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'watchdog\.ps1' } | ForEach-Object {
            try { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch { }
        }
        $lock = Join-Path $env:TEMP 'claude-code-alert\watchdog.lock'
        if (Test-Path $lock) { Remove-Item $lock -Force -ErrorAction SilentlyContinue }
    } else {
        # 立即拉起看门狗，恢复卡住检测
        $wd = Join-Path $PSScriptRoot 'start-watchdog.ps1'
        if (Test-Path $wd) {
            Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $wd) -ErrorAction SilentlyContinue
        }
    }
}

function Update-PluginToggleUI {
    $enabled = Get-PluginEnabled
    if ($enabled) {
        $elpPluginState.Fill = [System.Windows.Media.BrushConverter]::new().ConvertFrom('#34C759')
        $lblPluginState.Text = $loc.pluginEnabled
        $lblPluginHint.Text = $loc.pluginHintOn
        $btnTogglePlugin.Content = $loc.toggleDisable
    } else {
        $elpPluginState.Fill = [System.Windows.Media.BrushConverter]::new().ConvertFrom('#B0B0B0')
        $lblPluginState.Text = $loc.pluginDisabled
        $lblPluginHint.Text = $loc.pluginHintOff
        $btnTogglePlugin.Content = $loc.toggleEnable
    }
}

# Flip all scene-sound + watchdog toggles at once (used by the master Disable/Enable switch).
# Includes chkStuck (stuck-detection, part of the watchdog card) so "禁用" visually clears everything.
function Set-AllEventToggles([bool]$on) {
    $chkPermission.IsChecked = $on
    $chkComplete.IsChecked  = $on
    $chkError.IsChecked     = $on
    $chkIdle.IsChecked      = $on
    $chkStuck.IsChecked     = $on
    $chkWatchdog.IsChecked  = $on
}
$script:loadingConfig = $false

$btnTogglePlugin.Add_Click({
    $cur = Get-PluginEnabled
    $new = -not $cur
    Set-PluginEnabled -enable $new
    # keep the Scope radio in sync so Save stays consistent
    if ($new) { $rbGlobal.IsChecked = $true } else { $rbDisabled.IsChecked = $true }
    Update-PluginToggleUI
})

# ===== Wire event handlers =====
$sldVolume.Add_ValueChanged({ $lblVolume.Content = "$([math]::Round($sldVolume.Value))%" })
$sldThreshold.Add_ValueChanged({ $lblThreshold.Content = "$([int]$sldThreshold.Value)s" })

$btnBrowsePermission.Add_Click({ Browse-Sound $txtPermission })
$btnBrowseComplete.Add_Click({ Browse-Sound $txtComplete })
$btnBrowseError.Add_Click({ Browse-Sound $txtError })
$btnBrowseIdle.Add_Click({ Browse-Sound $txtIdle })
$btnBrowseStuck.Add_Click({ Browse-Sound $txtStuck })

$btnTestPermission.Add_Click({ $s = if ($txtPermission.Text) { $txtPermission.Text } else { Join-Path $pluginRoot 'sounds/permission.wav' }; Play-SoundAsync $s })
$btnTestComplete.Add_Click({ $s = if ($txtComplete.Text) { $txtComplete.Text } else { Join-Path $pluginRoot 'sounds/complete.wav' }; Play-SoundAsync $s })
$btnTestError.Add_Click({ $s = if ($txtError.Text) { $txtError.Text } else { Join-Path $pluginRoot 'sounds/error.wav' }; Play-SoundAsync $s })
$btnTestIdle.Add_Click({ $s = if ($txtIdle.Text) { $txtIdle.Text } else { Join-Path $pluginRoot 'sounds/idle.wav' }; Play-SoundAsync $s })
$btnTestStuck.Add_Click({ $s = if ($txtStuck.Text) { $txtStuck.Text } else { Join-Path $pluginRoot 'sounds/stuck.wav' }; Play-SoundAsync $s })

$btnBrowseProject.Add_Click({
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = if ($lang -eq "zh") { $zhLocale.folderBrowse } else { $enLocale.folderBrowse }
    $dlg.ShowNewFolderButton = $true
    if ($txtProjectPath.Text) { $dlg.SelectedPath = $txtProjectPath.Text }
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txtProjectPath.Text = $dlg.SelectedPath
    }
})

# Scope radio buttons: enable project path only when "Current Project" is selected
function Update-ProjectControls {
    $isProject = $rbProject.IsChecked
    $txtProjectPath.IsEnabled = $isProject
    $btnBrowseProject.IsEnabled = $isProject
}
$rbGlobal.Add_Checked({ Update-ProjectControls })
$rbProject.Add_Checked({ Update-ProjectControls })
$rbDisabled.Add_Checked({ Update-ProjectControls; if (-not $script:loadingConfig) { Set-AllEventToggles $false } })
$rbDisabled.Add_Unchecked({ if (-not $script:loadingConfig) { Set-AllEventToggles $true } })

$btnDefaults.Add_Click({ Restore-Defaults })
$btnSave.Add_Click({ Save-ConfigFromGUI; $Window.Close() })
$btnCancel.Add_Click({ $Window.DialogResult = $false; $Window.Close() })

# Language switcher
$cmbLanguage.Add_SelectionChanged({
    $idx = $cmbLanguage.SelectedIndex
    $newLang = if ($idx -eq 1) { "zh" } else { "en" }
    if ($newLang -ne $lang) {
        $script:lang = $newLang
        $script:loc = Get-Locale $newLang
        Apply-Locale $script:loc
        Load-ConfigToGUI
        Update-PluginToggleUI
    }
})

# ===== Show =====
Load-ConfigToGUI
Update-ProjectControls
Update-PluginToggleUI
$null = $Window.ShowDialog()

# Cleanup
if ($mutex) { try { $mutex.ReleaseMutex(); $mutex.Close() } catch { } }
