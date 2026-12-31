# OSysDoc.ps1 - arayuz. Kontroller ve onarim komutlari Kontroller.ps1 icindedir.
# -Yoneticisiz: yukseltmeden acar (deneme icin); yonetici isteyen kontroller "Bilinmiyor" gorunur.
param([switch]$Yoneticisiz)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
# Konsol gizli oldugu icin hata gorunmez, program hic acilmamis gibi olurdu.
trap { $h = $_.Exception.Message; [void][Windows.MessageBox]::Show($(try { Cevir "OSysDoc açılamadı: $h" } catch { $h }), 'OSysDoc'); break }
. (Join-Path $PSScriptRoot 'Kontroller.ps1')

if (!$YoneticiMi -and !$Yoneticisiz) {
    try { Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" }
    catch { [void][Windows.MessageBox]::Show((Cevir 'OSysDoc yönetici izni olmadan çalışamaz.'), 'OSysDoc') }
    exit
}
$null = New-Item -ItemType Directory -Force $KayitKlasoru

# Havuz ekran karti bellegini kullanir; pencere kart yerine islemciyle cizilir.
[Windows.Media.RenderOptions]::ProcessRenderMode = 'SoftwareOnly'

class Satir {
    [string]$Id; [string]$Kategori; [string]$Ad; [string]$Derece; [string]$Bulgu; [string]$Komut; [string]$Tur; [bool]$Toplu
    [string]$YAd; [string]$YBulgu; [string]$YKategori; [string]$YDerece; [string]$YDugme; [string]$YGizle   # ekranda gorunen (cevrilmis) yazilar
    [bool]$Gizli; [string]$GizleYazi; [bool]$Secili; [string]$Dugme; [string]$Eylem; [bool]$Arac; [double]$Oran; [int]$Sira; [int]$No; [string]$Grup; [string]$YGrup; [string[]]$Liste; [bool]$Acik; [string]$Ac   # Liste: bulgunun altinda acilip kapanan adlar. Ac: silinebilen disk satirinda "Aç" dugmesinin komutu
}

# Ekranda ve raporda gorunen derece adlari. Program icinde ve kayitlarda İyi/Orta/Kötü kalir.
$Etiket = @{ 'İyi' = 'Sağlam'; 'Orta' = 'Dikkat'; 'Kötü' = 'Acil'; 'Görmezden gelinen' = 'Yoksayılan' }
function Goster([string]$d) { Cevir $(if ($Etiket[$d]) { $Etiket[$d] } else { $d }) }
# Renkler koyu temaya gore yazilir; acik temada asagidaki karsiliklari kullanilir. Listede olmayan renk iki temada da aynidir.
# Pencerede bu renkler kaynaktir (r2B2D30 gibi); TemaRenkleri kaynagi degistirince pencere yeniden acilmadan boyanir.
$TemaDosyasi = Join-Path $KayitKlasoru 'tema.txt'
$AcikMi = (Test-Path $TemaDosyasi) -and (Get-Content $TemaDosyasi -TotalCount 1) -eq 'acik'
$AcikRenk = @{
    '#2B2D30' = '#F3F5F7'; '#232528' = '#E7EBEE'; '#323539' = '#FFFFFF'; '#33363A' = '#FFFFFF'; '#2E3135' = '#DBE1E6'; '#3A3E43' = '#FFFFFF'; '#1D1F22' = '#D5DBE0'   # zeminler
    '#3D4147' = '#DEE4E9'; '#454A50' = '#DEE4E9'; '#4A4E54' = '#C5CCD3'; '#565B61' = '#C5CCD3'; '#55595F' = '#D5DBE0'; '#6A6F76' = '#A9B2BA'; '#8A9098' = '#7A838C'   # dugmeler, cizgiler
    '#E8E8E8' = '#1F2328'; '#F0F0F0' = '#1F2328'; '#C9CDD2' = '#3C434A'; '#B9BEC4' = '#4A525A'; '#9AA0A7' = '#5C656E'; '#8F959C' = '#5C656E'; '#A9C1DC' = '#285B80'   # yazilar
    '#FEFEFE' = '#000000'; '#F8F8F8' = '#3C434A'; '#FDFDFD' = '#26759B'; '#3E4247' = '#EDF1F4'; '#1B1D1F' = '#CBD2D8'
    '#F08A84' = '#B3322C'; '#F0923F' = '#B85A0C'; '#6DBB75' = '#2F7D3A'; '#E0C04A' = '#836A0C'; '#C97B3D' = '#D98A4B'; '#C2A83E' = '#D9BE4E'
}
function Renk([string]$k) { if ($AcikMi -and $AcikRenk[$k]) { $AcikRenk[$k] } else { $k } }
function RenkKaynagi([string]$x) { [regex]::Replace($x, '(?<!Color)=(["''])#([0-9A-F]{6})\1', { param($e) if ($AcikRenk["#$($e.Groups[2].Value)"]) { "=$($e.Groups[1].Value){DynamicResource r$($e.Groups[2].Value)}$($e.Groups[1].Value)" } else { $e.Value } }) }
# Pencere metnindeki renkleri temaya, sabit yazilari dile cevirir. Renk gecisleri (Color) kaynaktan okuyamaz, o anki temayla yazilir.
function XamlCevir([string]$x) {
    $x = [regex]::Replace((RenkKaynagi $x), '(?<=Color=")#[0-9A-F]{6}(?=")', { param($e) Renk $e.Value })
    if ($Dil -eq 'tr') { return $x }
    [regex]::Replace($x, '(?<= (?:Text|Content|ToolTip|Header|Title|AutomationProperties\.Name)=")[^"{&]+(?=")', { param($e) [Security.SecurityElement]::Escape((Cevir $e.Value)) })
}

# Windows'ta animasyonlar kapatildiysa gecisler de aninda olur.
$Animasyon = [Windows.SystemParameters]::ClientAreaAnimation
$Sure = if ($Animasyon) { '0:0:0.16' } else { '0:0:0' }
function Gecis([string]$Hedef, [string]$Ozellik, [string]$Deger) {
    "<BeginStoryboard><Storyboard><DoubleAnimation Storyboard.TargetName='$Hedef' Storyboard.TargetProperty='$Ozellik' To='$Deger' Duration='$Sure'/></Storyboard></BeginStoryboard>"
}
function Tetik([string]$Kosul, [string]$Hedef, [string]$Ozellik, [string]$Acik, [string]$Kapali) {
    "<Trigger Property='$Kosul' Value='True'><Trigger.EnterActions>$(Gecis $Hedef $Ozellik $Acik)</Trigger.EnterActions><Trigger.ExitActions>$(Gecis $Hedef $Ozellik $Kapali)</Trigger.ExitActions></Trigger>"
}
# Zemin: secili degilken. Canli: seciliyken. SimgeRengi: yalniz derecelerde, secili degilken simgenin rengi.
function MenuOgesi([string]$Ad, [string]$Simge, [string]$Canli = '#26759B', [string]$SimgeRengi, [string]$Zemin = 'Transparent', [int]$Yan = 0) {
    $s = if ($SimgeRengi) { "<TextBlock.Style><Style TargetType='TextBlock'><Setter Property='Foreground' Value='$SimgeRengi'/><Style.Triggers><DataTrigger Binding='{Binding IsChecked, RelativeSource={RelativeSource AncestorType=RadioButton}}' Value='True'><Setter Property='Foreground' Value='White'/></DataTrigger></Style.Triggers></Style></TextBlock.Style>" }
    "<RadioButton Tag='$Ad' DataContext='$Canli' Background='$Zemin' Margin='$Yan,0,$Yan,$(if ($Yan) { 6 } else { 3 })'><DockPanel><TextBlock Text='&#x$Simge;' FontFamily='{StaticResource Simge}' FontSize='16' Width='28' VerticalAlignment='Center'>$s</TextBlock><TextBlock DockPanel.Dock='Right' VerticalAlignment='Center'/><TextBlock Text='$([Security.SecurityElement]::Escape((Goster $Ad)))' VerticalAlignment='Center'/></DockPanel></RadioButton>"
}
# Listenin ustundeki sekme.
function SekmeOgesi([string]$Ad, [string]$Simge, [string]$Canli = '#26759B', [string]$SimgeRengi) { MenuOgesi $Ad $Simge $Canli $SimgeRengi '#3D4147' 4 }
# Menu grubu basligi; altindaki panel acilip kapanir. Sagdaki yazi kapaliyken de acil sayisini gosterir.
function GrupBasligi([string]$Ad, [string]$Simge, [switch]$Altsiz) {
    "<Button Tag='grup' AutomationProperties.Name='$(Cevir "$Ad grubu")' Margin='0,0,0,2' Style='{StaticResource Grup}'><DockPanel><TextBlock Text='&#x$Simge;' FontFamily='{StaticResource Simge}' FontSize='15' Width='27' VerticalAlignment='Center'/><TextBlock DockPanel.Dock='Right' Text='$(if (!$Altsiz) { '&#xE76C;' })' FontFamily='{StaticResource Simge}' FontSize='11' VerticalAlignment='Center' Margin='8,0,0,0'/><TextBlock DockPanel.Dock='Right' FontSize='12' Foreground='#F08A84' VerticalAlignment='Center'/><TextBlock Text='$(Cevir $Ad)' VerticalAlignment='Center'/></DockPanel></Button>"
}
[xml]$xaml = XamlCevir @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="OSysDoc $Surum" Width="1360" Height="820" MinWidth="1080" MinHeight="720" WindowStartupLocation="CenterScreen"
        Background="#2B2D30" Foreground="#E8E8E8" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13">
  <Window.Resources>
    <FontFamily x:Key="Simge">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>
    <Style TargetType="Button">
      <Setter Property="Padding" Value="14,9"/><Setter Property="Background" Value="#3D4147"/><Setter Property="BorderBrush" Value="Transparent"/><Setter Property="Foreground" Value="#F0F0F0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Grid>
          <Border CornerRadius="6" BorderThickness="1" BorderBrush="{TemplateBinding BorderBrush}" Background="{TemplateBinding Background}"/>
          <Border x:Name="Isik" CornerRadius="6" Background="#FEFEFE" Opacity="0"/>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}">
            <TextBlock x:Name="Resim" Text="{TemplateBinding Uid}" FontFamily="{StaticResource Simge}" FontSize="15" Margin="0,0,9,0" VerticalAlignment="Center"/><ContentPresenter VerticalAlignment="Center"/>
          </StackPanel>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="Uid" Value=""><Setter TargetName="Resim" Property="Visibility" Value="Collapsed"/></Trigger>
          $(Tetik IsMouseOver Isik Opacity 0.10 0)
          $(Tetik IsPressed Isik Opacity 0.22 0.10)
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
      <Style.Triggers><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger></Style.Triggers>
    </Style>
    <Style x:Key="Grup" TargetType="Button">
      <Setter Property="Background" Value="#2E3135"/>
      <Setter Property="FontSize" Value="15"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Foreground" Value="#C9CDD2"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Grid><Border CornerRadius="7" Background="{TemplateBinding Background}"/><Border x:Name="Isik" CornerRadius="7" Background="#FEFEFE" Opacity="0"/><ContentPresenter Margin="12,10,12,10"/></Grid>
        <ControlTemplate.Triggers>$(Tetik IsMouseOver Isik Opacity 0.08 0)</ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="ListeAc" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="HorizontalAlignment" Value="Left"/><Setter Property="Margin" Value="0,7,0,2"/><Setter Property="Foreground" Value="#A9C1DC"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToggleButton">
        <Border x:Name="Zemin" CornerRadius="6" Background="#3D4147" Padding="10,4"><StackPanel Orientation="Horizontal">
          <TextBlock x:Name="Ok" Text="&#xE76C;" FontFamily="{StaticResource Simge}" FontSize="10" Margin="0,0,8,0" VerticalAlignment="Center"/><TextBlock x:Name="Yazi" Text="Listeyi göster" FontSize="12"/></StackPanel></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Zemin" Property="Background" Value="#565B61"/></Trigger>
          <Trigger Property="IsChecked" Value="True"><Setter TargetName="Ok" Property="Text" Value="&#xE70D;"/><Setter TargetName="Yazi" Property="Text" Value="$(Cevir 'Listeyi gizle')"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="RadioButton">
      <Setter Property="GroupName" Value="Derece"/><Setter Property="Foreground" Value="#C9CDD2"/><Setter Property="Padding" Value="14,9,16,9"/><Setter Property="FontSize" Value="14"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Grid>
          <Border CornerRadius="6" Background="{TemplateBinding Background}"/>
          <Border x:Name="Canli" CornerRadius="6" Background="{Binding DataContext, RelativeSource={RelativeSource TemplatedParent}}" Opacity="0"/>
          <Border x:Name="Isik" CornerRadius="6" Background="#FEFEFE" Opacity="0"/>
          <ContentPresenter Margin="{TemplateBinding Padding}"/>
        </Grid>
        <ControlTemplate.Triggers>
          $(Tetik IsMouseOver Isik Opacity 0.08 0)
          $(Tetik IsChecked Canli Opacity 1 0)
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
      <Style.Triggers><Trigger Property="IsChecked" Value="True"><Setter Property="Foreground" Value="White"/></Trigger></Style.Triggers>
    </Style>
    <Style TargetType="GridViewColumnHeader">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="GridViewColumnHeader">
        <Grid Background="Transparent"><TextBlock Text="{TemplateBinding Content}" Foreground="#C9CDD2" Margin="8,7"/>
          <Thumb x:Name="PART_HeaderGripper" HorizontalAlignment="Right" Width="6" Cursor="SizeWE"><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="Transparent" BorderBrush="#55595F" BorderThickness="0,0,1,0"/></ControlTemplate></Thumb.Template></Thumb></Grid>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="CheckBox">
        <Grid Background="Transparent" Width="40" Height="40">
          <Border Width="20" Height="20" CornerRadius="5" BorderThickness="2" BorderBrush="#8A9098" Background="#2B2D30"/>
          <Border x:Name="Kare" Width="20" Height="20" CornerRadius="5" BorderThickness="2" BorderBrush="#FDFDFD" Opacity="0"/>
          <Border x:Name="Dolu" Width="20" Height="20" CornerRadius="5" Background="#26759B" RenderTransformOrigin="0.5,0.5"><Border.RenderTransform><ScaleTransform ScaleX="0" ScaleY="0"/></Border.RenderTransform>
            <TextBlock Text="&#xE73E;" FontFamily="{StaticResource Simge}" FontSize="13" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        </Grid>
        <ControlTemplate.Triggers>
          $(Tetik IsMouseOver Kare Opacity 1 0)
          $(Tetik IsChecked Dolu '(UIElement.RenderTransform).(ScaleTransform.ScaleX)' 1 0)
          $(Tetik IsChecked Dolu '(UIElement.RenderTransform).(ScaleTransform.ScaleY)' 1 0)
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ListViewItem">
      <Setter Property="Foreground" Value="#E8E8E8"/><Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="VerticalContentAlignment" Value="Top"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListViewItem">
        <Grid Background="Transparent"><Border x:Name="Kutu" Background="#3E4247" CornerRadius="6" Opacity="0"/><GridViewRowPresenter Margin="0,6" Content="{TemplateBinding Content}" Columns="{TemplateBinding GridView.ColumnCollection}" VerticalAlignment="Center"/></Grid>
        <ControlTemplate.Triggers>$(Tetik IsMouseOver Kutu Opacity 1 0)</ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
      <Style.Triggers><DataTrigger Binding="{Binding Liste}" Value="{x:Null}"><Setter Property="VerticalContentAlignment" Value="Center"/></DataTrigger></Style.Triggers>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="12"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Border Background="#2B2D30"><Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0"/></Track.DecreaseRepeatButton>
          <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0"/></Track.IncreaseRepeatButton>
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="4" Margin="2" Background="#6A6F76"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
        </Track></Border></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ContextMenu"><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ContextMenu"><Border Background="#323539" BorderBrush="#4A4E54" BorderThickness="1" CornerRadius="8" Padding="4"><ItemsPresenter/></Border></ControlTemplate></Setter.Value></Setter></Style>
    <Style TargetType="MenuItem"><Setter Property="Foreground" Value="#F0F0F0"/><Setter Property="FontSize" Value="14"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="MenuItem"><Border x:Name="Zemin" Background="Transparent" CornerRadius="6" Padding="10,7,24,7"><StackPanel Orientation="Horizontal">
        <TextBlock x:Name="Im" Text="&#xE73E;" FontFamily="{StaticResource Simge}" FontSize="12" Width="22" VerticalAlignment="Center" Opacity="0"/><ContentPresenter ContentSource="Header"/></StackPanel></Border>
        <ControlTemplate.Triggers><Trigger Property="IsHighlighted" Value="True"><Setter TargetName="Zemin" Property="Background" Value="#3D4147"/></Trigger><Trigger Property="IsChecked" Value="True"><Setter TargetName="Im" Property="Opacity" Value="1"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
  </Window.Resources>
  <Grid x:Name="Tuval">
  <Grid x:Name="Govde" RenderTransformOrigin="0.5,0.5"><Grid.RenderTransform><ScaleTransform/></Grid.RenderTransform>
    <Grid.ColumnDefinitions><ColumnDefinition Width="224"/><ColumnDefinition/></Grid.ColumnDefinitions>
    <Border Background="#232528"><DockPanel Margin="14,20,14,16">
      <Image x:Name="Logo" DockPanel.Dock="Top" Width="192" RenderOptions.BitmapScalingMode="HighQuality" Margin="0,0,0,4" HorizontalAlignment="Center" AutomationProperties.Name="OSysDoc"/>
      <TextBlock DockPanel.Dock="Top" HorizontalAlignment="Center" Margin="0,0,0,12" FontSize="12" Foreground="#9AA0A7" Text="Sürüm $Surum"/>
      <DockPanel DockPanel.Dock="Bottom"><Button x:Name="DilDugme" Uid="&#xE774;" DockPanel.Dock="Right" Padding="9,9" Margin="6,0,0,0" ToolTip="Dil değişince program yeniden açılır."/><Button x:Name="TemaDugme" DockPanel.Dock="Right" FontFamily="{StaticResource Simge}" FontSize="15" Padding="9,9" Margin="6,0,0,0" AutomationProperties.Name="Tema"/><Button x:Name="Kayitlar" Content="Kayıtlar" Padding="6,9"/></DockPanel>
      <Grid x:Name="MenuAlani">
      <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="-8,-6"><StackPanel x:Name="Filtreler" Margin="8,6" VerticalAlignment="Top">
        $(GrupBasligi 'Sağlık' E95E -Altsiz)
        $(GrupBasligi 'Teşhis' E9D9)
        <StackPanel Visibility="Collapsed" ClipToBounds="True" Margin="-8,0,-8,4"><StackPanel Margin="8,4,8,6">
          $(MenuOgesi 'Ne Sorunun Var?' E897)
          $(MenuOgesi 'Ne Değişti?' E81C)
        </StackPanel></StackPanel>
        $(GrupBasligi 'Bakım' E90F)
        <StackPanel Visibility="Collapsed" ClipToBounds="True" Margin="-8,0,-8,4"><StackPanel Margin="8,4,8,6">
          $(MenuOgesi 'Sürücüler' E772)
          $(MenuOgesi 'Güncellemeler' E896)
          $(MenuOgesi 'Temizlik' EA99)
          $(MenuOgesi 'Disk' EDA2)
          $(MenuOgesi 'Bellek' EEA0)
        </StackPanel></StackPanel>
        $(GrupBasligi 'Sistem' E770)
        <StackPanel Visibility="Collapsed" ClipToBounds="True" Margin="-8,0,-8,4"><StackPanel Margin="8,4,8,6">
          $(MenuOgesi 'Programlar' ECAA)
          $(MenuOgesi 'Başlangıç' E7E8)
          $(MenuOgesi 'Gizlilik' EA18)
          $(MenuOgesi 'Donanım' E950)
          $(MenuOgesi 'Güvenlik Duvarı' EA18)
          $(MenuOgesi 'Geri Al' E7A7)
        </StackPanel></StackPanel>
      </StackPanel></ScrollViewer>
      <Button x:Name="SahneYeri" VerticalAlignment="Bottom" HorizontalAlignment="Center" Margin="0,0,0,10" Visibility="Collapsed" AutomationProperties.Name="Ustayla konuş">
        <Button.Template><ControlTemplate TargetType="Button"><Grid Background="Transparent"><ContentPresenter/></Grid></ControlTemplate></Button.Template></Button>
      <Popup x:Name="Balon" PlacementTarget="{Binding ElementName=SahneYeri}" Placement="Right" HorizontalOffset="-14" VerticalOffset="-6" AllowsTransparency="True" PopupAnimation="Fade">
        <Grid MaxWidth="330"><Path Data="M14,26 L0,40 L14,46 Z" Fill="#3D4147"/>
          <Border Background="#3D4147" CornerRadius="10" Padding="16,12" Margin="13,0,0,0" MinWidth="170" MinHeight="58"><StackPanel VerticalAlignment="Center">
            <TextBlock x:Name="BalonYazi" TextWrapping="Wrap" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" Foreground="#F0F0F0"/>
            <Button x:Name="BalonDugme" Background="#26759B" Foreground="White" Padding="12,5" Margin="0,10,0,0" HorizontalAlignment="Left"/></StackPanel></Border></Grid></Popup></Grid>
    </DockPanel></Border>
    <DockPanel Grid.Column="1" Margin="22,18,18,16">
      <DockPanel DockPanel.Dock="Top">
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top" Margin="16,4,0,0">
          <Button x:Name="HizliTara" Uid="&#xE721;" Background="#26759B" Foreground="White" Content="Hızlı Tara" FontWeight="SemiBold"/>
          <Button x:Name="DerinTara" Uid="&#xE9D9;" Content="Derin Tara" ToolTip="Disk ve sistem dosyalarını da ayrıntılı tarar; uzun sürer." Margin="8,0"/>
          <Button x:Name="TumunuOnar" Uid="&#xE90F;" Content="Tümünü Onar" IsEnabled="False"/>
          <Grid x:Name="AraYeri" Width="210" Margin="0,0,8,0" Visibility="Collapsed"><Border Background="#323539" BorderBrush="#565B61" BorderThickness="1" CornerRadius="7"/>
            <TextBlock x:Name="AraIpucu" Text="Listede ara" Foreground="#8F959C" Margin="13,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
            <TextBox x:Name="Ara" AutomationProperties.Name="Listede ara" Background="Transparent" BorderThickness="0" Foreground="#E8E8E8" CaretBrush="#E8E8E8" Margin="10,0" VerticalContentAlignment="Center"/></Grid>
          <Button x:Name="HepsiniSec" Uid="&#xE73A;" Content="Hepsini Seç" Visibility="Collapsed" Margin="0,0,8,0"/>
          <Button x:Name="ListeTara" Uid="&#xE72C;" Background="#26759B" Foreground="White" Content="Bu Listeyi Tara" FontWeight="SemiBold" Visibility="Collapsed"/>
        </StackPanel>
        <StackPanel>
          <TextBlock x:Name="Baslik" Text="Taramaya hazır" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="26" FontWeight="SemiBold"/>
          <TextBlock x:Name="Durum" TextWrapping="Wrap" Margin="1,3,0,0" MinHeight="36" Foreground="#B9BEC4" Text="Tarama hiçbir şeyi değiştirmez."/>
        </StackPanel>
      </DockPanel>
      <Grid DockPanel.Dock="Top" Height="56" Margin="0,4,0,8">
        <Canvas x:Name="Nabiz"/>
        <Canvas ClipToBounds="True"><Ellipse x:Name="Benek" Canvas.Left="0" Width="8" Height="8" Fill="#F8F8F8" Canvas.Top="26" Visibility="Hidden" RenderTransformOrigin="0.5,0.5"><Ellipse.RenderTransform><ScaleTransform/></Ellipse.RenderTransform></Ellipse></Canvas>
      </Grid>
      <UniformGrid x:Name="Serit" DockPanel.Dock="Top" Rows="1" Margin="-4,0,-4,6">
        <UniformGrid.Resources><Style TargetType="RadioButton" BasedOn="{StaticResource {x:Type RadioButton}}"><Setter Property="Padding" Value="11,6,12,6"/><Setter Property="FontSize" Value="13"/></Style></UniformGrid.Resources>
        $(SekmeOgesi 'Tümü' E71D)
        $(SekmeOgesi 'Sorunlular' E7C1)
        $(SekmeOgesi 'İyi' E73E '#3F7F47' '#6DBB75')
        $(SekmeOgesi 'Orta' E7BA '#AD5B1C' '#F0923F')
        $(SekmeOgesi 'Kötü' E783 '#B5443F' '#F08A84')
        $(SekmeOgesi 'Bilinmiyor' E9CE '#806A12' '#E0C04A')
        $(SekmeOgesi 'Kilitli' E72E '#8A5426' '#F0923F')
        $(SekmeOgesi 'Görmezden gelinen' ED1A)
      </UniformGrid>
      <UniformGrid x:Name="SekmeSeridi" DockPanel.Dock="Top" HorizontalAlignment="Left" Rows="1" Margin="-4,0,-4,6" Visibility="Collapsed">
        <UniformGrid.Resources><Style TargetType="RadioButton" BasedOn="{StaticResource {x:Type RadioButton}}"><Setter Property="GroupName" Value="SayfaSekmesi"/><Setter Property="Padding" Value="11,6,12,6"/><Setter Property="FontSize" Value="13"/></Style></UniformGrid.Resources>
        $(SekmeOgesi 'Klasörler' E8B7)
        $(SekmeOgesi 'Dosyalar' E8A5)
        $(SekmeOgesi 'Kopyalar' E8C8)
        $(SekmeOgesi 'Kurulu programlar' ECAA)
        $(SekmeOgesi 'Store uygulamaları' E719)
        $(SekmeOgesi 'Paylaşılan parçalar' E8F1)
        $(SekmeOgesi 'Sistem' E770)
        $(SekmeOgesi 'Kullanıcı' E77B)
        $(SekmeOgesi 'Kötü' E783 '#B5443F' '#F08A84')
        $(SekmeOgesi 'Orta' E7BA '#AD5B1C' '#F0923F')
        $(SekmeOgesi 'Bilinmiyor' E9CE '#806A12' '#E0C04A')
        $(SekmeOgesi 'Ne Değişti?' E81C)
        $(SekmeOgesi 'İyi' E73E '#3F7F47' '#6DBB75')
        $(SekmeOgesi 'Yoksayılanlar' ED1A)
        $(SekmeOgesi 'Bilgi' E946)
      </UniformGrid>
      <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
        <Button x:Name="SeciliOnar" DockPanel.Dock="Right" Uid="&#xE90F;" Background="#26759B" Foreground="White" Content="Seçilenleri Onar" FontWeight="SemiBold" IsEnabled="False"/>
        <Button x:Name="SorunBildir" DockPanel.Dock="Left" Uid="&#xED15;" Content="Sorun Bildir" ToolTip="Kişisel bilgi içermeyen bir rapor hazırlar ve GitHub sayfasını açar."/>
        <Button x:Name="Haftalik" DockPanel.Dock="Left" Uid="&#xE787;" Margin="8,0,0,0" ToolTip="Haftada bir kısa tarama yapar, yalnız yeni bir sorun varsa haber verir."/>
        <TextBlock x:Name="SecimYazi" VerticalAlignment="Center" HorizontalAlignment="Right" Foreground="#B9BEC4" Margin="0,0,14,0" Text="Onarmak istediklerinin kutusunu işaretle."/>
      </DockPanel>
      <Grid><Grid.RowDefinitions><RowDefinition/><RowDefinition x:Name="KonsolSatiri" Height="0"/></Grid.RowDefinitions>
      <Border x:Name="KonsolPaneli" Grid.Row="1" Background="#232528" CornerRadius="8" Padding="8,6,8,8" Margin="0,8,0,0"><DockPanel>
        <DockPanel DockPanel.Dock="Top" Margin="6,0,0,6">
          <Button x:Name="KonsolDurdur" DockPanel.Dock="Right" Uid="&#xE71A;" Background="#B5443F" Foreground="White" Content="Durdur" Padding="10,4" FontSize="12" ToolTip="Onarımı yarıda keser; sıradakiler de çalışmaz."/>
          <TextBlock x:Name="KonsolBaslik" FontWeight="SemiBold" Foreground="#A9C1DC" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
        </DockPanel>
        <Border x:Name="KonsolYeri" Background="#26292D"/>
      </DockPanel></Border>
      <ListView x:Name="Liste" ScrollViewer.HorizontalScrollBarVisibility="Disabled" HorizontalContentAlignment="Stretch" Foreground="#E8E8E8">
        <ListView.RenderTransform><TranslateTransform/></ListView.RenderTransform>
        <ListView.Template><ControlTemplate TargetType="ListView"><Border Background="#323539" CornerRadius="8" Padding="6,2,4,6"><ScrollViewer Style="{DynamicResource {x:Static GridView.GridViewScrollViewerStyleKey}}"><ItemsPresenter/></ScrollViewer></Border></ControlTemplate></ListView.Template>
        <ListView.GroupStyle><GroupStyle><GroupStyle.HeaderTemplate><DataTemplate>
          <TextBlock Text="{Binding Items[0].YGrup}" FontSize="15" FontWeight="SemiBold" Foreground="#A9C1DC" Margin="8,14,0,4"/>
        </DataTemplate></GroupStyle.HeaderTemplate></GroupStyle></ListView.GroupStyle>
      <ListView.View><GridView>
        <GridViewColumn Header="" Width="44"><GridViewColumn.CellTemplate><DataTemplate>
          <CheckBox x:Name="S" IsChecked="{Binding Secili, Mode=TwoWay}" AutomationProperties.Name="{Binding YAd}" ToolTip="Onarılacaklara ekle" Visibility="Collapsed" HorizontalAlignment="Left" Margin="-6,0"/>
          <DataTemplate.Triggers><DataTrigger Binding="{Binding Tur}" Value="Onar"><Setter TargetName="S" Property="Visibility" Value="Visible"/></DataTrigger><DataTrigger Binding="{Binding Gizli}" Value="True"><Setter TargetName="S" Property="Visibility" Value="Collapsed"/></DataTrigger></DataTemplate.Triggers>
        </DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
        <GridViewColumn Header="Derece" Width="100"><GridViewColumn.CellTemplate><DataTemplate>
          <Border x:Name="Rozet" CornerRadius="4" Padding="8,3" Background="#C2A83E" HorizontalAlignment="Left"><TextBlock x:Name="RozetYazi" Text="{Binding YDerece}" Foreground="#1E1E1E" FontWeight="SemiBold" FontSize="12"/></Border>
          <DataTemplate.Triggers>
            <DataTrigger Binding="{Binding Derece}" Value="İyi"><Setter TargetName="RozetYazi" Property="Text" Value="$(Goster 'İyi')"/><Setter TargetName="Rozet" Property="Background" Value="#4C7A50"/><Setter TargetName="RozetYazi" Property="Foreground" Value="White"/></DataTrigger>
            <DataTrigger Binding="{Binding Derece}" Value="Orta"><Setter TargetName="RozetYazi" Property="Text" Value="$(Goster 'Orta')"/><Setter TargetName="Rozet" Property="Background" Value="#C97B3D"/></DataTrigger>
            <DataTrigger Binding="{Binding Arac}" Value="True"><Setter TargetName="Rozet" Property="Background" Value="#454A50"/><Setter TargetName="RozetYazi" Property="Foreground" Value="#E8E8E8"/></DataTrigger>
            <DataTrigger Binding="{Binding Derece}" Value="Kapalı"><Setter TargetName="Rozet" Property="Background" Value="#2B2D30"/><Setter TargetName="RozetYazi" Property="Foreground" Value="#8F959C"/></DataTrigger>
            <DataTrigger Binding="{Binding Derece}" Value="Kötü"><Setter TargetName="RozetYazi" Property="Text" Value="$(Goster 'Kötü')"/><Setter TargetName="Rozet" Property="Background" Value="#A3403C"/><Setter TargetName="RozetYazi" Property="Foreground" Value="White"/></DataTrigger>
          </DataTemplate.Triggers></DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
        <GridViewColumn Header="Bileşen" Width="235"><GridViewColumn.CellTemplate><DataTemplate><StackPanel><TextBlock Text="{Binding YAd}" TextWrapping="Wrap"/><TextBlock x:Name="KA" Text="{Binding YKategori}" TextWrapping="Wrap" FontSize="11" Foreground="#8F959C"/></StackPanel>
          <DataTemplate.Triggers><DataTrigger Binding="{Binding Arac}" Value="True"><Setter TargetName="KA" Property="Visibility" Value="Collapsed"/></DataTrigger></DataTemplate.Triggers></DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
        <GridViewColumn Header="Bulgu" Width="400"><GridViewColumn.CellTemplate><DataTemplate><StackPanel><TextBlock Text="{Binding YBulgu}" TextWrapping="Wrap"/>
          <Border x:Name="Cubuk" Height="7" CornerRadius="3" Background="#1D1F22" Margin="0,5,14,1" ClipToBounds="True"><Border Background="#26759B" CornerRadius="3" RenderTransformOrigin="0,0.5"><Border.RenderTransform><ScaleTransform ScaleX="{Binding Oran}"/></Border.RenderTransform></Border></Border>
          <ToggleButton x:Name="LB" Style="{StaticResource ListeAc}" IsChecked="{Binding Acik}"/>
          <Border x:Name="LK" Background="#2B2D30" CornerRadius="6" Padding="12,8,0,8" Margin="0,4,0,2" Visibility="Collapsed"><ItemsControl ItemsSource="{Binding Liste}" Focusable="False">
            <ItemsControl.ItemsPanel><ItemsPanelTemplate><WrapPanel ItemWidth="230"/></ItemsPanelTemplate></ItemsControl.ItemsPanel>
            <ItemsControl.ItemTemplate><DataTemplate><TextBlock Text="{Binding}" ToolTip="{Binding}" TextTrimming="CharacterEllipsis" FontSize="12" Foreground="#C9CDD2" Margin="0,3,14,3"/></DataTemplate></ItemsControl.ItemTemplate></ItemsControl></Border></StackPanel>
          <DataTemplate.Triggers><DataTrigger Binding="{Binding IsChecked, ElementName=LB}" Value="True"><Setter TargetName="LK" Property="Visibility" Value="Visible"/></DataTrigger><DataTrigger Binding="{Binding Liste}" Value="{x:Null}"><Setter TargetName="LB" Property="Visibility" Value="Collapsed"/></DataTrigger><DataTrigger Binding="{Binding Oran}" Value="0"><Setter TargetName="Cubuk" Property="Visibility" Value="Collapsed"/></DataTrigger></DataTemplate.Triggers></DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
        <GridViewColumn Header="Çalışacak komut" Width="285"><GridViewColumn.CellTemplate><DataTemplate><TextBox x:Name="KM" Text="{Binding Komut, Mode=OneWay}" IsReadOnly="True" BorderThickness="0" Background="Transparent" Foreground="#C9CDD2" TextWrapping="Wrap" MaxHeight="68" VerticalScrollBarVisibility="Auto" FontFamily="Consolas" FontSize="12"/><DataTemplate.Triggers><DataTrigger Binding="{Binding Arac}" Value="True"><Setter TargetName="KM" Property="Visibility" Value="Collapsed"/></DataTrigger></DataTemplate.Triggers></DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
        <GridViewColumn Header="" Width="130"><GridViewColumn.CellTemplate><DataTemplate>
          <StackPanel>
            <Button x:Name="A" Tag="Ac" Content="Aç" Margin="0,2" Padding="8,4" FontSize="12" HorizontalAlignment="Stretch"/>
            <Button x:Name="B" Background="#26759B" Foreground="White" Content="{Binding YDugme}" Margin="0,2" Padding="8,5" HorizontalAlignment="Stretch"/>
            <Button x:Name="G" Tag="Gizle" Content="{Binding YGizle}" Margin="0,2" Padding="8,4" FontSize="12" HorizontalAlignment="Stretch" Background="Transparent" BorderBrush="#565B61" Foreground="#C9CDD2"/>
          </StackPanel>
          <DataTemplate.Triggers><DataTrigger Binding="{Binding Ac}" Value=""><Setter TargetName="A" Property="Visibility" Value="Collapsed"/></DataTrigger><DataTrigger Binding="{Binding Tur}" Value=""><Setter TargetName="B" Property="Visibility" Value="Collapsed"/></DataTrigger><DataTrigger Binding="{Binding Tur}" Value="Sıradan çıkar"><Setter TargetName="B" Property="Background" Value="#3D4147"/><Setter TargetName="B" Property="Foreground" Value="#F0F0F0"/></DataTrigger><DataTrigger Binding="{Binding Tur}" Value="Aç"><Setter TargetName="B" Property="Background" Value="#3D4147"/><Setter TargetName="B" Property="Foreground" Value="#F0F0F0"/></DataTrigger><DataTrigger Binding="{Binding Dugme}" Value="Kaldır"><Setter TargetName="B" Property="Background" Value="#3D4147"/><Setter TargetName="B" Property="Foreground" Value="#F08A84"/></DataTrigger><DataTrigger Binding="{Binding Dugme}" Value="Sil"><Setter TargetName="B" Property="Background" Value="#3D4147"/><Setter TargetName="B" Property="Foreground" Value="#F08A84"/></DataTrigger><DataTrigger Binding="{Binding Tur}" Value="Kilitli"><Setter TargetName="B" Property="Background" Value="#1A1A1A"/><Setter TargetName="B" Property="Foreground" Value="#C97B3D"/><Setter TargetName="B" Property="BorderBrush" Value="#C97B3D"/><Setter TargetName="B" Property="Opacity" Value="1"/><Setter TargetName="B" Property="IsEnabled" Value="False"/></DataTrigger><DataTrigger Binding="{Binding GizleYazi}" Value=""><Setter TargetName="G" Property="Visibility" Value="Collapsed"/></DataTrigger><MultiDataTrigger><MultiDataTrigger.Conditions><Condition Binding="{Binding Gizli}" Value="True"/><Condition Binding="{Binding Tur}" Value="Onar"/></MultiDataTrigger.Conditions><Setter TargetName="B" Property="Visibility" Value="Collapsed"/></MultiDataTrigger></DataTemplate.Triggers>
        </DataTemplate></GridViewColumn.CellTemplate></GridViewColumn>
      </GridView></ListView.View>
      </ListView>
      </Grid>
    </DockPanel>
  </Grid>
  <Grid x:Name="Karsilama">
    <Border x:Name="KFon"><Border.Background><RadialGradientBrush><GradientStop Color="#3A3E43" Offset="0"/><GradientStop Color="#232528" Offset="1"/></RadialGradientBrush></Border.Background></Border>
    <Image x:Name="KLogo" Height="146" VerticalAlignment="Top" HorizontalAlignment="Center" Margin="0,18,0,0" RenderOptions.BitmapScalingMode="HighQuality" Opacity="0" AutomationProperties.Name="OSysDoc: Operating System Maintenance Doctor"/>
    <Grid x:Name="Sahne" Width="340" Height="340" Margin="0,20,0,0" RenderTransformOrigin="0.5,0.5"><Grid.RenderTransform><ScaleTransform ScaleX="0" ScaleY="0"/></Grid.RenderTransform>
      <Ellipse x:Name="Nefes" Width="270" Height="270" Stroke="#12BECA" StrokeThickness="3" Opacity="0" RenderTransformOrigin="0.5,0.5"><Ellipse.RenderTransform><ScaleTransform/></Ellipse.RenderTransform></Ellipse>
      <Ellipse Width="306" Height="306" Stroke="#1D1F22" StrokeThickness="16"/>
      <Canvas x:Name="Halka" Width="340" Height="340"/>
      <Button x:Name="Cember" Width="256" Height="256" AutomationProperties.Name="Açılışı geç">
        <Button.Template><ControlTemplate TargetType="Button">
          <Grid RenderTransformOrigin="0.5,0.5"><Grid.RenderTransform><ScaleTransform/></Grid.RenderTransform>
            <Ellipse Margin="0,6,0,-6" Fill="#17181A"/>
            <Ellipse><Ellipse.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#5A6067" Offset="0"/><GradientStop Color="#3B3F44" Offset="0.5"/><GradientStop Color="#2A2D31" Offset="1"/></LinearGradientBrush></Ellipse.Fill></Ellipse>
            <Ellipse Margin="1" Stroke="#40FFFFFF" StrokeThickness="1"/>
            <Ellipse x:Name="Isik" Fill="White" Opacity="0"/>
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Grid>
          <ControlTemplate.Triggers>$(Tetik IsMouseOver Isik Opacity 0.09 0)</ControlTemplate.Triggers></ControlTemplate></Button.Template>
        <Canvas x:Name="Mercek" Width="130" Height="130"><Canvas.RenderTransform><TranslateTransform/></Canvas.RenderTransform>
          <Line X1="84" Y1="84" X2="118" Y2="118" StrokeThickness="22" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Stroke="#17181A"/>
          <Line X1="84" Y1="82" X2="117" Y2="115" StrokeThickness="17" StrokeStartLineCap="Round" StrokeEndLineCap="Round"><Line.Stroke><LinearGradientBrush StartPoint="1,0" EndPoint="0,1"><GradientStop Color="#8A929B" Offset="0"/><GradientStop Color="#4A5058" Offset="1"/></LinearGradientBrush></Line.Stroke></Line>
          <Ellipse Width="96" Height="96" StrokeThickness="11"><Ellipse.Stroke><LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#F4F6F8" Offset="0"/><GradientStop Color="#8D959E" Offset="1"/></LinearGradientBrush></Ellipse.Stroke>
            <Ellipse.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop x:Name="Cam1" Color="#C012BECA" Offset="0"/><GradientStop x:Name="Cam2" Color="#6012BECA" Offset="1"/></LinearGradientBrush></Ellipse.Fill></Ellipse>
          <Path Data="M24,46 A24,24 0 0 1 46,24" Stroke="#B0FFFFFF" StrokeThickness="5" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
        </Canvas>
      </Button>
    </Grid>
    <StackPanel x:Name="KYazi" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,490,0,0" Opacity="0">
      <TextBlock x:Name="KBaslik" Text="Hazırlanıyor" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="24" FontWeight="SemiBold" HorizontalAlignment="Center"/>
      <TextBlock x:Name="KAlt" Text="Kontroller yükleniyor" Foreground="#B9BEC4" FontSize="14" HorizontalAlignment="Center" Margin="0,6,0,16"/>
    </StackPanel>
    <Canvas x:Name="Duman" Width="0" Height="0" Margin="0,20,0,0" IsHitTestVisible="False"/>
  </Grid>
  </Grid>
</Window>
"@
$w = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
foreach ($n in 'Filtreler','HizliTara','DerinTara','TumunuOnar','Kayitlar','DilDugme','TemaDugme','Baslik','Durum','Nabiz','Benek','Tuval','Balon','BalonYazi','BalonDugme','Logo','SeciliOnar','SecimYazi','ListeTara','HepsiniSec','Govde','Karsilama','KFon','Sahne','Nefes','Halka','Cember','Mercek','KYazi','KBaslik','KAlt','KLogo','Duman','Liste','Serit','SekmeSeridi','MenuAlani','SahneYeri','SorunBildir','Haftalik','Cam1','Cam2','Ara','AraYeri','AraIpucu','KonsolSatiri','KonsolPaneli','KonsolYeri','KonsolBaslik','KonsolDurdur') { Set-Variable $n $w.FindName($n) }

function TemaRenkleri {
    foreach ($k in $AcikRenk.Keys) { $f = [Windows.Media.SolidColorBrush]::new([Windows.Media.ColorConverter]::ConvertFromString((Renk $k))); $f.Freeze(); $w.Resources["r$($k.Substring(1))"] = $f.PSObject.BaseObject }
    $TemaDugme.Content = [string][char]$(if ($AcikMi) { 0xE708 } else { 0xE706 }); $TemaDugme.ToolTip = Cevir $(if ($AcikMi) { 'Koyu temaya geç.' } else { 'Açık temaya geç.' })
}
TemaRenkleri

$satirlar = New-Object 'Collections.ObjectModel.ObservableCollection[object]'
$gorunum = [Windows.Data.CollectionViewSource]::GetDefaultView($satirlar)
$gorunum.GroupDescriptions.Add((New-Object Windows.Data.PropertyGroupDescription 'Grup'))
$Liste.ItemsSource = $gorunum

$script:tarama = New-Object Collections.Generic.List[object]   # calisan taramalar
$script:taranan = New-Object Collections.Generic.HashSet[string]   # bu oturumda sonucu gelen kontroller
$KontrolSirasi = @{}; foreach ($k in $Kontroller) { $KontrolSirasi[$k.Id] = $KontrolSirasi.Count }
$script:onarim = $null       # calisan onarim penceresi
$script:nabizAdet = 0        # taranacak kontrol sayisi; nabiz cizgisinde her kontrol bir atimdir
$script:sira = New-Object Collections.Generic.List[string]   # bekleyen onarimlarin Anahtar degerleri
$script:noktaTamam = $false  # bu oturumda geri yukleme noktasi asamasi gecildi mi

# Gormezden gelinenler. Sorun kotulesirse veya bulgu (sayilar haric) degisirse satir yeniden gorunur.
$GizliDosyasi = Join-Path $KayitKlasoru 'gormezden-gelinen.json'
$script:gizliler = @(JsonOku $GizliDosyasi)
$Agirlik = @{ 'Bilinmiyor' = 0; 'Orta' = 1; 'Kötü' = 2 }
# Disk hatasinda parantez icinde o an takili disk yazar; bellek cikarilinca yoksayilan satir geri gelmesin.
function Sade([string]$b) { $b -replace '[\d.,]+', '#' -replace ' \(şu an: ?[^)]*\)' }
# Yoksayilan disk ve donanim hatasi, sayisi artinca da yeniden gorunur. Eskiler 30 gunluk pencereden ciktikca saklanan sayi duser.
function HataSayisi($s) { if ($s.Id -in 'DiskOlay','Whea' -and $s.Derece -ne 'Bilinmiyor') { if ($s.Bulgu -match 'günde (\d+)') { [int]$Matches[1] } else { 0 } } }
# Guncellemede satirin adi surumle degisir; yoksayilan program winget kimliginden, o yoksa adinin sayisiz halinden taninir.
function GizliAdi($s) { if ($s.Id -ne 'ProgGuncel') { $s.Ad } elseif ($s.Komut -match "ProgramGuncelle '(.+?)'") { $Matches[1] } else { Sade $s.Ad } }
$YerIdleri = 'DiskKlasor','DiskDosya'   # Sil ve Yoksay dugmesi olan disk satirlari
function GizliIsaretle($s) {
    $n = HataSayisi $s
    foreach ($g in $script:gizliler | Where-Object { $null -ne $n -and $_.Id -eq $s.Id -and $_.Ad -eq $s.Ad -and ($null -eq $_.Sayi -or $n -lt $_.Sayi) }) {
        $g | Add-Member Sayi $n -Force; ConvertTo-Json -InputObject @($script:gizliler) | Set-Content $GizliDosyasi -Encoding UTF8
    }
    if (($s.Arac -and $s.Derece -notin 'Klasör','Dosya' -and ($s.Derece -ne 'Yeni sürüm' -or $s.Tur -eq 'Kilitli')) -or $s.Derece -eq 'İyi') { $s.GizleYazi = ''; return }
    $s.Gizli = [bool]($script:gizliler | Where-Object { $_.Id -eq $s.Id -and $_.Ad -eq (GizliAdi $s) -and (Sade $_.Bulgu) -eq (Sade $s.Bulgu) -and $Agirlik[$_.Derece] -ge $Agirlik[$s.Derece] -and ($null -eq $n -or $n -le $_.Sayi) })
    $s.GizleYazi = if ($s.Gizli) { 'Geri al' } else { 'Yoksay' }; $s.YGizle = Cevir $s.GizleYazi
}
function GizliDegistir($s) {
    $kalan = @($script:gizliler | Where-Object { !($_.Id -eq $s.Id -and $_.Ad -eq (GizliAdi $s)) })
    if (!$s.Gizli) { $kalan += [pscustomobject]@{ Id = $s.Id; Ad = GizliAdi $s; Derece = $s.Derece; Bulgu = Sade $s.Bulgu; Sayi = HataSayisi $s } }
    ConvertTo-Json -InputObject $kalan | Set-Content $GizliDosyasi -Encoding UTF8
    $script:gizliler = $kalan
    GizliIsaretle $s
    if ($s.Arac) { SiraVer $s; [void]$satirlar.Remove($s); $yer = 0; while ($yer -lt $satirlar.Count -and ($satirlar[$yer].Sira -lt $s.Sira -or ($satirlar[$yer].Sira -eq $s.Sira -and $satirlar[$yer].No -lt $s.No))) { $yer++ }; $satirlar.Insert($yer, $s) }   # No: geri alinan satir eski yerine doner
    $Durum.Text = Cevir $(if ($s.Gizli -and $s.Arac) { "Yoksayılıyor: $($s.Ad). Geri almak için Yoksayılanlar sekmesine bak." } elseif ($s.Gizli) { "Yoksayılıyor: $($s.Ad). Durum değişirse yeniden görünür." } else { "Yeniden listede: $($s.Ad)" })
    $gorunum.Refresh(); Guncelle; NabizCiz; RaporYaz
}
$script:secim = 'Tümü'
# Saglik'in dugmeleri soldaki menude degil, nabiz cizgisinin altindaki seritte durur. Ilki (Tümü) gorunmez; Saglik'a basinca o secilir.
$Gruplar = @([pscustomobject]@{ Bas = $Filtreler.Children[0]; Panel = $Serit; Ogeler = @($Serit.Children) }) + @(for ($i = 1; $i -lt $Filtreler.Children.Count; $i += 2) { [pscustomobject]@{ Bas = $Filtreler.Children[$i]; Panel = $Filtreler.Children[$i + 1]; Ogeler = @($Filtreler.Children[$i + 1].Children[0].Children) } })
$Serit.Children[0].Visibility = 'Collapsed'
$MenuOgeleri = @($Gruplar.Ogeler)
# Ayni anda tek grup aciktir; acik gruba tiklamak onu kapatir.
function GrupAc($Grup, [bool]$Ac = $true) {
    foreach ($g in $Gruplar) {
        if ($g.Panel -eq $Serit) {
            $secili = $g.Ogeler.IsChecked -contains $true; $g.Bas.Foreground = if ($secili) { 'White' } else { Renk '#C9CDD2' }
            $g.Bas.Background = if ($secili) { '#26759B' } else { Renk '#2E3135' }; $g.Bas.Content.Children[2].Foreground = if ($secili) { 'White' } else { Renk '#F08A84' }; $Serit.Visibility = if ($secili) { 'Visible' } else { 'Collapsed' }; continue
        }
        $acik = $Ac -and $g -eq $Grup; $g.Bas.Content.Children[1].Text = [string][char]$(if ($acik) { 0xE70D } else { 0xE76C })
        $g.Bas.Foreground = if ($g.Ogeler.IsChecked -contains $true) { Renk '#F0F0F0' } else { Renk '#C9CDD2' }
        if ($acik -and $g.Panel.Visibility -ne 'Visible') { $g.Panel.Visibility = 'Visible'; Canlandir $g.Panel ([Windows.FrameworkElement]::MaxHeightProperty) ($g.Ogeler.Count * 60) 260 0 }
        elseif (!$acik) { $g.Panel.Visibility = 'Collapsed' }
    }
}
# Arac menulerinde komut sutunu yoktur (komut onay kutusunda yazar) ve uzun liste icin yalniz gorunen satirlar cizilir.
function Sutunlar {
    $k = $Liste.View.Columns; $bos = [Math]::Max(100, $Liste.ActualWidth - 34 - 44 - 96 - 136); $o = if ($AracMenusu[$script:secim] -and !(SikayetAcik)) { .34, .66, 0 } else { .24, .43, .33 }
    $k[0].Width = 44; $k[1].Width = 96; $k[2].Width = $bos * $o[0]; $k[3].Width = $bos * $o[1]; $k[4].Width = $bos * $o[2]; $k[5].Width = 136
}
$AracMenusu = @{ 'Programlar' = 'Programlar*'; 'Başlangıç' = 'Başlangıç'; 'Gizlilik' = 'Gizlilik'; 'Geri Al' = 'Geri Al'; 'Disk' = 'Disk:*'; 'Bellek' = 'Bellek'; 'Güncellemeler' = 'Güncellemeler*'; 'Donanım' = 'Donanım'; 'Güvenlik Duvarı' = 'Güvenlik Duvarı*'; 'Ne Sorunun Var?' = 'Ne Sorunun Var?'; 'Ne Değişti?' = 'Ne Değişti?' }
# Secilen sikayet varken menude sikayet listesi yerine o kontrollerin sonuclari gorunur.
$script:sikayet = $null
function SikayetAcik { $script:secim -eq 'Ne Sorunun Var?' -and $script:sikayet }
function SikayetBak([string]$Id) {
    if ($script:onarim -or $script:sira.Count) { return }
    $script:sikayet = $Sikayetler | Where-Object Id -eq $Id; $script:secilenSekme = ''; Sutunlar; SekmeKur; $gorunum.Refresh()
    TaramaBaslat @($script:sikayet.Idler) {
        if (!(SikayetAcik)) { TaramaYazisi; return }
        $n = @($satirlar | Where-Object { (SayfaSatiri $_) -and $_.Derece -in 'Orta','Kötü' }).Count
        $Durum.Text = "$(Cevir $(if ($n) { "$n olası sebep bulundu; önce Acil olanlara bak." } else { 'Bu şikâyete yol açacak bir sorun bulunamadı.' })) $(Cevir $script:sikayet.Oneri)"
        RaporYaz
    }
}
function SikayetKapat { $script:sikayet = $null; TaramaYazisi; Sutunlar; SekmeKur; $gorunum.Refresh(); Guncelle }
# Turkce I/ı/İ/i ayrimi aramayi bozmasin: "nvidia" yazinca "NVIDIA" da bulunur.
function AramaSade([string]$m) { ($m -creplace '[ıİ]', 'i').ToLowerInvariant() }
$script:aranan = ''
# Birden cok basligi olan sayfada her baslik bir sekmedir. Derece sekmesi yalniz satiri varsa gorunur; tek derece kalirsa sekme yoktur.
$DereceSekmeleri = 'Kötü','Orta','Bilinmiyor','Ne Değişti?','İyi'   # Ne Değişti?: iki sikayette derecesi olmayan degisiklik kayitlari
$Sekmeler = @{ 'Disk' = 'Klasörler','Dosyalar','Kopyalar','Yoksayılanlar'; 'Programlar' = 'Kurulu programlar','Store uygulamaları','Paylaşılan parçalar'; 'Güncellemeler' = 'Sistem','Kullanıcı','Yoksayılanlar','Bilgi'; 'Sürücüler' = $DereceSekmeleri; 'Temizlik' = $DereceSekmeleri }
$SekmeKontrolu = @{ 'Klasörler' = 'DiskKlasor'; 'Dosyalar' = 'DiskDosya'; 'Kopyalar' = 'Kopya'; 'Kurulu programlar' = 'Programlar'; 'Store uygulamaları' = 'Magaza'; 'Paylaşılan parçalar' = 'Parcalar'; 'Sistem' = 'ProgGuncel'; 'Kullanıcı' = 'ProgGuncel'; 'Bilgi' = 'ProgGuncel'; 'Ne Değişti?' = 'Degisim' }
$script:sekme = ''; $script:secilenSekme = ''; $script:sayfa = @(); $script:sekmeKuruluyor = $false   # sekme: acik olan. secilenSekme: kullanicinin bu sayfada bastigi. sayfa: butun sekmelerin satirlari
# Guncellemelerde Sistem: baska programlarin kullandigi ortak parcalar (Visual C++, .NET ...). Bilgi: guncellemesi olmayan satirlar.
function GuncelTuru($x) { if ($x.Derece -notin 'Yeni sürüm','Eski kayıt') { 'Bilgi' } elseif ($x.Ad -match $PaylasilanDesen) { 'Sistem' } else { 'Kullanıcı' } }
function SekmeSatiri($x, [string]$Sekme) { if ($Sekme -eq 'Yoksayılanlar') { $x.Gizli } elseif ($Sekme -in 'Sistem','Kullanıcı','Bilgi') { !$x.Gizli -and (GuncelTuru $x) -eq $Sekme } elseif ($SekmeKontrolu[$Sekme]) { !$x.Gizli -and $x.Id -eq $SekmeKontrolu[$Sekme] } else { $x.Derece -eq $Sekme } }
function SekmeKur {
    $script:sayfa = @($satirlar | Where-Object { SayfaSatiri $_ })
    $l = @(if (SikayetAcik) { $DereceSekmeleri } else { $Sekmeler[$script:secim] }) -ne $null; $n = @{}
    foreach ($s in $l) { $n[$s] = @($script:sayfa | Where-Object { SekmeSatiri $_ $s }).Count }
    if ($l -contains 'Kötü') { $l = @($l | Where-Object { $n[$_] }); if ($l.Count -lt 2) { $l = @() } }
    $script:sekme = if ($script:secilenSekme -in $l) { $script:secilenSekme } elseif ($dolu = $l | Where-Object { $n[$_] -and $_ -ne 'Yoksayılanlar' } | Select-Object -First 1) { $dolu } elseif ($l) { $l[0] } else { '' }
    $SekmeSeridi.Visibility = if ($l) { 'Visible' } else { 'Collapsed' }; $script:sekmeKuruluyor = $true
    foreach ($b in $SekmeSeridi.Children) {
        $b.Visibility = if ($b.Tag -in $l) { 'Visible' } else { 'Collapsed' }; if ($b.Tag -notin $l) { continue }
        if ($b.Tag -eq $script:sekme) { $b.IsChecked = $true }
        # Taranirken uc nokta, taranmamisken bosluk gorunur.
        $s = $n[$b.Tag]; $k = $SekmeKontrolu[$b.Tag]
        $b.Content.Children[1].Text = if ($s -or !$k -or $script:taranan.Contains($k)) { $s } elseif ($k -in $script:tarama.Idler) { '…' } else { '' }; [Windows.Automation.AutomationProperties]::SetName($b, "$(Goster $b.Tag): $s")
    }
    $script:sekmeKuruluyor = $false
}
function Gorunur($x) { (SayfaSatiri $x) -and (!$script:sekme -or (SekmeSatiri $x $script:sekme)) }
function SayfaSatiri($x) {
    if (SikayetAcik) { return $x.Id -in $script:sikayet.Idler -and !$x.Gizli }
    if ($script:secim -eq 'Görmezden gelinen') { return $x.Gizli }
    if ($x.Gizli -and !$x.Arac) { return $false }   # yoksayilan guncelleme ve disk satiri kendi sayfasindaki sekmede durur
    if ($AracMenusu[$script:secim]) { return $x.Arac -and $x.Kategori -like $AracMenusu[$script:secim] -and (!$script:aranan -or (AramaSade "$($x.YAd) $($x.YBulgu) $($x.Liste)").Contains($script:aranan)) }
    if ($x.Arac) { return $false }
    switch ($script:secim) { 'Tümü' { $true } 'Sorunlular' { $x.Derece -ne 'İyi' } 'Kilitli' { $x.Tur -eq 'Kilitli' } 'Sürücüler' { $x.Kategori -like 'Sürücü*' } 'Temizlik' { $x.Kategori -like 'Temizlik*' } default { $x.Derece -eq $script:secim } }
}
$gorunum.Filter = [Predicate[object]]{ param($x) Gorunur $x }
$script:ozet = ''

# Onarimi taramalar arasinda taniyan deger: yedek dosyasinin her taramada degisen adi disinda komutun kendisi.
function Anahtar($s) { $s.Komut -replace 'yedek-[\w-]+\.reg' }
function Secilenler { @($satirlar | Where-Object { $_.Secili -and $_.Tur -eq 'Onar' -and !$_.Gizli -and !($script:onarim -and (Anahtar $script:onarim.Satir) -eq (Anahtar $_)) }) }
# Hepsini Sec: programlar ve baslangic ogeleri topluca secilmez.
function Topluca($x) { $x.Tur -eq 'Onar' -and !$x.Gizli -and (!$x.Arac -or $x.Id -in 'Kopya','ProgGuncel' -or ($x.Id -eq 'Gizlilik' -and $x.Eylem -eq 'Kapat')) }
function Guncelle {
    $taraniyor = $script:tarama.Count -gt 0; $mesgul = $taraniyor -or $script:onarim -or $script:sira.Count
    $HizliTara.IsEnabled = $DerinTara.IsEnabled = !$mesgul; NabizAk; Hareket
    $degisti = $false
    foreach ($x in $satirlar) {
        if ($x.Tur -notin 'Onar','Sıradan çıkar') { continue }
        $t = if ($script:sira.Contains((Anahtar $x))) { 'Sıradan çıkar' } else { 'Onar' }
        if ($x.Tur -ne $t) { $x.Tur = $t; $degisti = $true }
    }
    foreach ($x in $satirlar) { $t = if ($x.Arac -and ($x.Tur -eq 'Onar' -or $x.Id -eq 'Sikayet')) { $x.Eylem } elseif ($x.Derece -eq 'İyi' -and $x.Tur -eq 'Onar') { 'Sil' } else { $x.Tur }; if ($x.Dugme -ne $t) { $x.Dugme = $t; $x.YDugme = Cevir $t; $degisti = $true } }
    $onceki = $script:sekme; SekmeKur
    if ($degisti -or $script:sekme -ne $onceki) { $gorunum.Refresh() }
    $sec = @(Secilenler); $n = $sec.Count; $aracli = $sec.Arac -contains $true
    $SeciliOnar.Content = Cevir $(if ($aracli) { 'Seçilenleri Uygula' } else { 'Seçilenleri Onar' })
    $SeciliOnar.IsEnabled = $n -gt 0 -and !$taraniyor
    $SecimYazi.Text = Cevir $(if ($n) { "$n $(if ($aracli) { 'işlem' } else { 'onarım' }) seçildi" } else { "$(if ($AracMenusu[$script:secim]) { 'İstediklerinin' } else { 'Onarmak istediklerinin' }) kutusunu işaretle." })
    $TumunuOnar.IsEnabled = !$mesgul -and @($satirlar | Where-Object { $_.Toplu -and !$_.Gizli }).Count -gt 0
    # Sag ustteki dugmeler secili menuye aittir.
    $tumu = $script:secim -eq 'Tümü'; $gorunen = @($script:sayfa | Where-Object { !$script:sekme -or (SekmeSatiri $_ $script:sekme) }); $secilebilir = @($gorunen | Where-Object { Topluca $_ })
    $HizliTara.Visibility = $DerinTara.Visibility = $TumunuOnar.Visibility = if ($tumu) { 'Visible' } else { 'Collapsed' }
    $ListeTara.Visibility = if ($tumu) { 'Collapsed' } else { 'Visible' }
    $AraYeri.Visibility = if ($AracMenusu[$script:secim] -and !(SikayetAcik) -and ($script:aranan -or $script:sayfa.Count -gt 12)) { 'Visible' } else { 'Collapsed' }
    $ListeTara.Content = Cevir $(if ($script:secim -eq 'Sürücüler') { 'Sürücüleri Tara' } elseif ($script:secim -eq 'Disk') { 'Diskleri Analiz Et' } else { 'Bu Listeyi Tara' })
    $ListeTara.IsEnabled = !$mesgul -and ($script:sayfa.Count -gt 0 -or $script:secim -in 'Disk','Sürücüler')
    $HepsiniSec.Visibility = if (!$tumu -and ($secilebilir -or (SikayetAcik))) { 'Visible' } else { 'Collapsed' }
    $HepsiniSec.Content = Cevir $(if (SikayetAcik) { 'Başka Sorun Seç' } elseif ($secilebilir.Secili -contains $false) { 'Hepsini Seç' } else { 'Seçimi Kaldır' })
    $HepsiniSec.IsEnabled = !$taraniyor
    $Baslik.Text = Cevir $(if ($script:onarim) { 'Onarım sürüyor' } elseif (SikayetAcik) { $script:sikayet.Ad } elseif (!$tumu -and (TaranmaDurumu $script:secim) -eq 'suruyor') { "$(Goster $script:secim) taranıyor" } elseif ($tumu -and $taraniyor) { 'Tarama sürüyor' }
        elseif (!$tumu) { "$(Goster $script:secim) ($(@($gorunen | Where-Object { !$_.Gizli -or $script:secim -eq 'Görmezden gelinen' -or $script:sekme -eq 'Yoksayılanlar' }).Count))" }
        elseif ($n = @($satirlar | Where-Object { !$_.Gizli -and $_.Derece -eq 'Kötü' }).Count) { "$n acil sorun var" }
        elseif ($n = @($satirlar | Where-Object { !$_.Gizli -and $_.Derece -eq 'Orta' }).Count) { "$n konu dikkat istiyor" }
        else { 'Her şey yolunda' })
    if ($satirlar.Count) {
        $s = @{}; foreach ($x in $satirlar) { if ($x.Gizli) { $s['Görmezden gelinen']++ } elseif ($x.Arac) { $s[$x.Kategori.Split(':')[0]]++ } else { $s[$x.Derece]++; $s['Tümü']++; if ($x.Derece -ne 'İyi') { $s['Sorunlular']++ }; if ($x.Tur -eq 'Kilitli') { $s['Kilitli']++ }; if ($x.Kategori -like 'Sürücü*') { $s['Sürücüler']++ }; if ($x.Kategori -like 'Temizlik*') { $s['Temizlik']++ } } }
        # Henuz taranmamis menude 0 yerine bosluk, taranirken uc nokta gorunur.
        $Bekleyen = @{}; foreach ($m in 'Sürücüler','Temizlik','Disk','Bellek','Programlar','Başlangıç','Gizlilik','Geri Al','Güncellemeler','Donanım','Güvenlik Duvarı','Ne Değişti?') { $h = TaranmaDurumu $m; if ($h -ne 'bitti') { $Bekleyen[$m] = $h } }
        $Gruplar[0].Bas.Content.Children[2].Text = Cevir $(if ($s['Kötü']) { "$($s['Kötü']) acil" } else { '' })
        foreach ($b in $MenuOgeleri) { $b.Content.Children[1].Text = if ($s[$b.Tag] -or !$Bekleyen[$b.Tag]) { [int]$s[$b.Tag] } elseif ($Bekleyen[$b.Tag] -eq 'suruyor') { '…' } else { '' }; [Windows.Automation.AutomationProperties]::SetName($b, "$(Goster $b.Tag): $([int]$s[$b.Tag])") }
        ($MenuOgeleri | Where-Object Tag -eq 'Ne Sorunun Var?').Content.Children[1].Text = ''
        $script:ozet = ('İyi','Orta','Kötü','Bilinmiyor','Görmezden gelinen' | ForEach-Object { "$(Goster $_): $([int]$s[$_])" }) -join '     '
    }
}
function Canlandir($Oge, $Ozellik, [double]$Hedef, [int]$Ms, [double]$Bas = [double]::NaN, [switch]$Surekli, [int]$Gecikme = 0, $Yumusak = (New-Object Windows.Media.Animation.CubicEase)) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation $Hedef, ([Windows.Duration][TimeSpan]::FromMilliseconds($(if ($Animasyon) { $Ms } else { 0 })))
    if (![double]::IsNaN($Bas)) { $a.From = $Bas }
    if ($Surekli) { $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever }
    else { $a.EasingFunction = $Yumusak }
    if ($Gecikme -and $Animasyon) { $a.BeginTime = [TimeSpan]::FromMilliseconds($Gecikme) }
    $Oge.BeginAnimation($Ozellik, $a)
}
# Secili sekme kalp gibi hafifce cift atar.
function SekmeAttir($Oge) {
    if ($script:atan) { foreach ($o in $OlcekX, $OlcekY) { $script:atan.RenderTransform.BeginAnimation($o, $null) } }
    $script:atan = $Oge; if (!$Oge) { return }
    $a = New-Object Windows.Media.Animation.DoubleAnimationUsingKeyFrames; $a.Duration = [Windows.Duration][TimeSpan]::FromMilliseconds(1500); $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever; [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($a, 30)
    foreach ($k in @(0, 1), @(.1, 1.03), @(.2, 1), @(.3, 1.018), @(.45, 1), @(1, 1)) { [void]$a.KeyFrames.Add((New-Object Windows.Media.Animation.EasingDoubleKeyFrame $k[1], ([Windows.Media.Animation.KeyTime]::FromPercent($k[0])), (New-Object Windows.Media.Animation.SineEase))) }
    $Oge.RenderTransformOrigin = '0.5,0.5'; $Oge.RenderTransform = New-Object Windows.Media.ScaleTransform
    foreach ($o in $OlcekX, $OlcekY) { $Oge.RenderTransform.BeginAnimation($o, $a) }
}
# Hareketler yalniz pencere simge durumuna kucultulunce durur. Odak olcu alinmaz: onay kutusu ve konsol odagi alinca hareket donuyordu.
$script:hareketli = $false; $script:atan = $null
function Hareket {
    $c = $w.WindowState -ne 'Minimized'
    if ($c -ne $script:hareketli) { $script:hareketli = $c; SahneOynat $c }
    # Saglik'ta gizli Tümü seciliyken grubun basligi atar.
    $sec = if ($c -and $Animasyon) { $MenuOgeleri | Where-Object IsChecked | Select-Object -First 1 }; if ($sec -and $sec -eq $Serit.Children[0]) { $sec = $Gruplar[0].Bas }
    if ($sec -ne $script:atan) { SekmeAttir $sec }
}
# Her kontrol bir atim: renk ve yukseklik o kontroldeki en kotu dereceyi gosterir.
$Atim = @{ 'İyi' = 8, '#5F9A64', 0; 'Bilinmiyor' = 4, '#C2A83E', 1; 'Orta' = 16, '#C97B3D', 2; 'Kötü' = 26, '#C9524D', 3 }   # yukseklik, renk, agirlik
# Atim bicimleri: (yatay oran, yukseklik carpani) ciftleri.
$AtimBicimi = @{
    Klasik = .14, 0, .21, .2, .28, 0, .36, -.16, .45, 1, .54, -.5, .6, 0, .72, .3, .84, 0; Cift = .1, 0, .2, .75, .28, -.35, .36, 0, .5, 1, .6, -.55, .68, 0
    Dalga = .08, .3, .17, .72, .27, 1, .37, .72, .46, 0, .55, -.5, .64, -.68, .73, -.5, .84, 0; Yanki = .1, 0, .2, 1, .3, -.72, .4, .5, .5, -.34, .6, .22, .7, -.1, .8, 0; Testere = .08, 0, .18, .55, .25, -.3, .38, 1, .46, -.6, .58, .7, .66, -.35, .78, .3, .86, 0
}
# Ritimler sirayla gelir, bes turda bir bastan baslar; araliklar, yukseklikler ve bicimler her turda yeniden kurayla secilir.
# Aralik: atim genisliginin en az ve en cok kati. Hiz: topun hizi. Ara: saglam bir atimin duraklama olasiligi.
$Ritimler = @{ Bicim = 'Klasik'; Aralik = .75, 1.25; Hiz = 1; Ara = 0 }, @{ Bicim = 'Cift', 'Klasik'; Aralik = .4, 1.7; Hiz = 1.35; Ara = .1 }, @{ Bicim = 'Dalga', 'Yanki'; Aralik = .7, 1.8; Hiz = .85; Ara = .15 },
    @{ Bicim = 'Klasik', 'Testere'; Aralik = .3, 2.4; Hiz = 1.1; Ara = .35 }, @{ Bicim = 'Klasik', 'Cift', 'Dalga', 'Yanki', 'Testere'; Aralik = .3, 2; Hiz = 1.2; Ara = .15 }
$script:nabizDerece = @(); $script:nabizSayisi = 0; $script:nabizNoktalari = @(); $script:tepeler = @(); $script:akan = $false; $script:ritimNo = 0; $NabizIzi = 420; $Zar = New-Object Random
function Kura([double]$Az, [double]$Cok) { $Az + $Zar.NextDouble() * ($Cok - $Az) }
function NabizCiz {
    $enKotu = [ordered]@{}
    foreach ($x in $satirlar | Sort-Object { $KontrolSirasi[$_.Id] }) {
        if ($x.Arac) { continue }
        $d = if ($x.Gizli) { 'İyi' } else { $x.Derece }
        if (!$enKotu.Contains($x.Id) -or $Atim[$d][2] -gt $Atim[$enKotu[$x.Id]][2]) { $enKotu[$x.Id] = $d }
    }
    $script:nabizDerece = @($enKotu.Values); $script:nabizSayisi = $enKotu.Count
    if ($script:akan -and (NabizAkmali)) { return }   # yeni sonuc siradaki turda cizilir
    NabizDuz; NabizAk
}
# Ritim verilmezse atimlar esit aralikla dizilir: tarama surerken cizgi boyle uzar.
function NabizKur($Ritim) {
    $en = $Nabiz.ActualWidth; $orta = 30; $n = $script:nabizDerece.Count; $Nabiz.Children.Clear(); $x0 = 0.0; $script:tepeler = @(); $ust = New-Object Collections.Generic.List[double]
    $pay = @(foreach ($d in $script:nabizDerece) { if ($Ritim) { (Kura $Ritim.Aralik[0] $Ritim.Aralik[1]) * $(if ($d -in 'Orta','Kötü') { 1.5 } else { 1 }) } else { 1 } })
    # Ucte iki olasilikla saglam atimlardan biri kalp cizer.
    $kalp = -1; if ($Ritim -and (Kura 0 3) -lt 2) { $iyiler = @(for ($i = 0; $i -lt $n; $i++) { if ($script:nabizDerece[$i] -eq 'İyi') { $i } }); if ($iyiler) { $kalp = $iyiler[$Zar.Next($iyiler.Count)]; $pay[$kalp] = [Math]::Max(1, $n / 24) } }
    $birim = if ($Ritim) { $en / [Math]::Max(1, ($pay | Measure-Object -Sum).Sum) } else { $en / [Math]::Max(1, [Math]::Max($script:nabizAdet, $n)) }
    for ($i = 0; $i -lt $n; $i++) {
        $d = $script:nabizDerece[$i]; $gen = $pay[$i] * $birim; $a = $Atim[$d][0]; $p = New-Object Collections.Generic.List[double]; $p.AddRange([double[]]@($x0, $orta)); $alt = $null
        if ($i -eq $kalp) {
            $m = $x0 + $gen / 2; $b = [Math]::Min(20, $gen * .42); $alt = New-Object Collections.Generic.List[double]; $alt.AddRange([double[]]@(($m - $b), $orta))
            foreach ($k in @(-1, 0), @(-.98, .4), @(-.82, .74), @(-.55, .9), @(-.28, .78), @(-.08, .5), @(0, .3), @(.08, .5), @(.28, .78), @(.55, .9), @(.82, .74), @(.98, .4), @(1, 0)) { $p.AddRange([double[]]@(($m + $k[0] * $b), ($orta - $k[1] * $b))) }
            foreach ($k in @(-.8, -.42), @(-.4, -.84), @(0, -1.15), @(.4, -.84), @(.8, -.42), @(1, 0)) { $alt.AddRange([double[]]@(($m + $k[0] * $b), ($orta - $k[1] * $b))) }
            $script:tepeler += , @(($m - $b * .55), 1.9); $script:tepeler += , @(($m + $b * .55), 1.9)
        }
        elseif (!$Ritim -or $d -ne 'İyi' -or (Kura 0 1) -ge $Ritim.Ara) {
            # Derece her turda okunsun: saglam hep alcak, acil hep yuksek kalir.
            if ($Ritim) { $a *= if ($d -eq 'İyi') { Kura .55 1.7 } elseif ($d -eq 'Kötü') { Kura .9 1 } else { Kura .9 1.15 } }
            $bicim = $AtimBicimi[$(if ($Ritim) { @($Ritim.Bicim)[$Zar.Next(@($Ritim.Bicim).Count)] } else { 'Klasik' })]
            for ($k = 0; $k -lt $bicim.Count; $k += 2) { $p.AddRange([double[]]@(($x0 + $bicim[$k] * $gen), ($orta - $bicim[$k + 1] * $a))); if ($bicim[$k + 1] -eq 1) { $script:tepeler += , @(($x0 + $bicim[$k] * $gen), (1 + $a / 20)) } }
        }
        $x0 += $gen; $p.AddRange([double[]]@($x0, $orta)); $ust.AddRange($p)
        foreach ($c in $p, $alt) { if ($c) { NabizCizgi $c $Atim[$d][1] } }
    }
    if ($x0 -lt $en - 1) { NabizCizgi @($x0, $orta, $en, $orta) '#4A4E54'; $ust.AddRange([double[]]@($x0, $orta, $en, $orta)) }
    $script:nabizNoktalari = $ust; $script:nabizSonu = $x0
}
function NabizCizgi($p, [string]$r) {
    $c = New-Object Windows.Shapes.Polyline; $c.StrokeThickness = 2; $c.StrokeLineJoin = 'Round'
    if ($AcikRenk[$r] -and $r -eq '#4A4E54') { $c.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, "r$($r.Substring(1))") } else { $c.Stroke = $r }
    for ($i = 0; $i -lt $p.Count; $i += 2) { $c.Points.Add([Windows.Point]::new($p[$i], $p[$i + 1])) }
    [void]$Nabiz.Children.Add($c)
}
function NabizDuz {
    $script:akan = $false; $nabizSaati.Stop(); $Nabiz.OpacityMask = $null
    foreach ($o in [Windows.Controls.Canvas]::LeftProperty, [Windows.Controls.Canvas]::TopProperty) { $Benek.BeginAnimation($o, $null) }; foreach ($o in $OlcekX, $OlcekY) { $Benek.RenderTransform.BeginAnimation($o, $null) }
    NabizKur; $Benek.Visibility = if ($script:tarama.Count) { 'Visible' } else { 'Hidden' }
    if ($script:tarama.Count) { Canlandir $Benek ([Windows.Controls.Canvas]::LeftProperty) ([Math]::Max(0, $script:nabizSonu - 4)) 200 }
}
# Cizgi tamamlaninca top onu cizerek gezer, arkasinda kalan iz soner. Pencere simge durumundayken durur.
function NabizAkmali { $Animasyon -and $Nabiz.ActualWidth -and $script:nabizDerece.Count -and $w.WindowState -ne 'Minimized' -and ($script:onarim -or $script:sira.Count -or $script:tarama.Dolu -notcontains $false) }
function NabizAk {
    $olsun = [bool](NabizAkmali); if ($olsun -eq $script:akan) { return }
    if ($olsun) { $script:akan = $true; NabizTuru } else { NabizDuz; Canlandir $Nabiz $Saydamlik 1 500 0 }
}
# Bir tur: yeni ritimle cizer, top gecer; iz tamamen sonunce sira oburune gelir.
function NabizTuru {
    $ritim = $Ritimler[$script:ritimNo % $Ritimler.Count]; $script:ritimNo++; NabizKur $ritim
    $en = $Nabiz.ActualWidth; $yol = $en + $NabizIzi; $ms = [int]($yol / .24 / $ritim.Hiz)
    $m = New-Object Windows.Media.LinearGradientBrush; $m.MappingMode = 'Absolute'; $m.StartPoint = [Windows.Point]::new(-$NabizIzi, 0); $m.EndPoint = [Windows.Point]::new(0, 0); $m.Transform = New-Object Windows.Media.TranslateTransform
    foreach ($g in @('#00FFFFFF', 0), @('#FFFFFFFF', .85), @('#FFFFFFFF', 1), @('#00FFFFFF', 1)) { $m.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.ColorConverter]::ConvertFromString($g[0])), $g[1])) }
    $sure = [Windows.Duration][TimeSpan]::FromMilliseconds($ms); $a = New-Object Windows.Media.Animation.DoubleAnimationUsingKeyFrames; $a.Duration = $sure; $b = New-Object Windows.Media.Animation.DoubleAnimationUsingKeyFrames; $b.Duration = $sure
    $p = $script:nabizNoktalari; for ($i = 0; $i -lt $p.Count; $i += 2) { [void]$a.KeyFrames.Add((New-Object Windows.Media.Animation.LinearDoubleKeyFrame ($p[$i + 1] - 4), ([Windows.Media.Animation.KeyTime]::FromPercent($p[$i] / $yol)))) }
    # Top her tepede, atimin yuksekligi kadar buyuyup kuculur.
    $son = 0; foreach ($t in $script:tepeler) { foreach ($k in @(-7, 1), @(0, $t[1]), @(9, 1)) { $yer = [Math]::Max($son, ($t[0] + $k[0]) / $yol); $son = $yer; [void]$b.KeyFrames.Add((New-Object Windows.Media.Animation.LinearDoubleKeyFrame $k[1], ([Windows.Media.Animation.KeyTime]::FromPercent($yer)))) } }
    $Nabiz.OpacityMask = $m; $Benek.Visibility = 'Visible'; $sol = New-Object Windows.Media.Animation.DoubleAnimation -4, ($yol - 4), $sure; $kay = New-Object Windows.Media.Animation.DoubleAnimation 0, $yol, $sure
    $m.Transform.BeginAnimation($KaymaX, $kay); $Benek.BeginAnimation([Windows.Controls.Canvas]::LeftProperty, $sol); $Benek.BeginAnimation([Windows.Controls.Canvas]::TopProperty, $a); foreach ($o in $OlcekX, $OlcekY) { $Benek.RenderTransform.BeginAnimation($o, $b) }
    $nabizSaati.Interval = [TimeSpan]::FromMilliseconds($ms); $nabizSaati.Start()
}
$nabizSaati = New-Object Windows.Threading.DispatcherTimer; $nabizSaati.Add_Tick({ $nabizSaati.Stop(); if ($script:akan) { NabizTuru } })
# ---- ACILIS: bilesenler yuklenirken gezinen buyutec ve dolan halka, sonra patlama
$Saydamlik = [Windows.UIElement]::OpacityProperty
$OlcekX = [Windows.Media.ScaleTransform]::ScaleXProperty; $OlcekY = [Windows.Media.ScaleTransform]::ScaleYProperty
$KaymaX = [Windows.Media.TranslateTransform]::XProperty; $KaymaY = [Windows.Media.TranslateTransform]::YProperty
$script:asama = 'bekliyor'   # bekliyor, aciliyor, kapali
$script:yanan = 0; $AcilisSuresi = 2800
# Uzun suren kontrollerin olculen suresi (0,1 sn); digerleri 3 sayilir. Yuzde sureyle orantilidir.
$Sureler = @{ SurucuGuncel = 91; WuTarih = 23; Dism = 20; Havuz = 19; Internet = 14; Imza = 12; Cop = 15; Lisans = 11; Programlar = 8; Magaza = 10; Baslangic = 12; Duvar = 10; DiskSaglik = 9; DiskOlay = 8; DerinDisk = 600; DerinDism = 3000; DerinSfc = 3000; DiskKlasor = 400; Kopya = 200; ProgGuncel = 40; Degisim = 25; Yavas = 30; Donanim = 10 }
function SureAl([string]$Id) { if ($Sureler[$Id]) { $Sureler[$Id] } else { 3 } }
function Olcekle($Oge, [double]$Hedef, [int]$Ms, [double]$Bas = [double]::NaN, [int]$Gecikme = 0, $Yumusak = (New-Object Windows.Media.Animation.CubicEase), [switch]$Surekli) {
    foreach ($o in $OlcekX, $OlcekY) { Canlandir $Oge.RenderTransform $o $Hedef $Ms $Bas -Gecikme $Gecikme -Yumusak $Yumusak -Surekli:$Surekli }
}
# 120 dilim: tepeden baslar, logonun renklerinden gecer (turkuaz, turuncu, kirmizi). Aradaki iki ton, gecis grilesmesin diye.
$Tonlar = @(18, 190, 202), @(150, 208, 150), @(246, 178, 62), @(230, 124, 34), @(200, 48, 46)
for ($i = 0; $i -lt 120; $i++) {
    $a1 = ($i * 3 - 90) * [Math]::PI / 180; $a2 = ($i * 3 - 86.6) * [Math]::PI / 180; $o = $i / 119.01 * 4; $n = [Math]::Floor($o); $o -= $n; $u = $Tonlar[$n]; $v = $Tonlar[$n + 1]
    $cizgi = New-Object Windows.Shapes.Line; $cizgi.StrokeThickness = 14; $cizgi.Opacity = 0
    $cizgi.X1 = 170 + 145 * [Math]::Cos($a1); $cizgi.Y1 = 170 + 145 * [Math]::Sin($a1); $cizgi.X2 = 170 + 145 * [Math]::Cos($a2); $cizgi.Y2 = 170 + 145 * [Math]::Sin($a2)
    $cizgi.Stroke = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb($u[0] + ($v[0] - $u[0]) * $o, $u[1] + ($v[1] - $u[1]) * $o, $u[2] + ($v[2] - $u[2]) * $o))
    [void]$Halka.Children.Add($cizgi)
}
function HalkaDoldur([int]$Dilim) {
    for ($i = $script:yanan; $i -lt $Dilim; $i++) { Canlandir $Halka.Children[$i] $Saydamlik 1 200 -Gecikme (($i - $script:yanan) * 8) }
    $script:yanan = [Math]::Max($script:yanan, $Dilim)
}
$script:perde = New-Object Windows.Threading.DispatcherTimer; $script:perde.Interval = [TimeSpan]::FromMilliseconds(2600)
$script:perde.Add_Tick({ $script:perde.Stop(); AcilisiKapat })
# Gizli animasyonlar islemciyi yormasin diye durdurulur.
function AcilisiKapat {
    $Karsilama.Visibility = 'Collapsed'; $Duman.Children.Clear()
    foreach ($x in @($Mercek.RenderTransform, $KaymaX), @($Mercek.RenderTransform, $KaymaY), @($Nefes, $Saydamlik), @($Nefes.RenderTransform, $OlcekX), @($Nefes.RenderTransform, $OlcekY), @($Cam1, $CamRengi), @($Cam2, $CamRengi)) { $x[0].BeginAnimation($x[1], $null) }
}
function Patlat {
    $script:asama = 'kapali'; $Karsilama.IsHitTestVisible = $false; [void]$Gruplar[0].Bas.Focus(); SahneSec
    if (!$Animasyon) { AcilisiKapat; return }
    HalkaDoldur 120; $KBaslik.Text = Cevir 'Hazır'; $KAlt.Text = ''
    $an = 450; $z = New-Object Random; $disa = New-Object Windows.Media.Animation.QuarticEase
    Olcekle $Sahne 0.9 200 -Gecikme ($an - 220); $Duman.Children.Clear()
    # Dumanin yumusak kenari tek firca ile cizilir.
    $firca = New-Object Windows.Media.RadialGradientBrush ([Windows.Media.Color]::FromArgb(230, 196, 202, 208)), ([Windows.Media.Color]::FromArgb(0, 150, 156, 162)); $firca.Freeze()
    function Parca($Sekil, [double]$En, [double]$Boy, [double]$Aci, [double]$Bas, [double]$Son, [double]$O1, [double]$O2, [double]$Isilti, [int]$Ms, [int]$Bekle) {
        $Sekil.Width = $En; $Sekil.Height = $Boy; $Sekil.Opacity = 0; $Sekil.RenderTransformOrigin = '0.5,0.5'
        $grup = New-Object Windows.Media.TransformGroup; $olcek = New-Object Windows.Media.ScaleTransform; $don = New-Object Windows.Media.RotateTransform ($Aci * 180 / [Math]::PI); $kay = New-Object Windows.Media.TranslateTransform
        foreach ($t in $olcek, $don, $kay) { $grup.Children.Add($t) }; $Sekil.RenderTransform = $grup
        [Windows.Controls.Canvas]::SetLeft($Sekil, -$En / 2); [Windows.Controls.Canvas]::SetTop($Sekil, -$Boy / 2); [void]$Duman.Children.Add($Sekil)
        Canlandir $kay $KaymaX ($Son * [Math]::Cos($Aci)) $Ms ($Bas * [Math]::Cos($Aci)) -Gecikme $Bekle -Yumusak $disa; Canlandir $kay $KaymaY ($Son * [Math]::Sin($Aci)) $Ms ($Bas * [Math]::Sin($Aci)) -Gecikme $Bekle -Yumusak $disa
        Canlandir $olcek $OlcekX $O2 $Ms $O1 -Gecikme $Bekle -Yumusak $disa; Canlandir $olcek $OlcekY $O2 $Ms $O1 -Gecikme $Bekle -Yumusak $disa
        Canlandir $Sekil $Saydamlik 0 $Ms $Isilti -Gecikme $Bekle -Yumusak $null
    }
    for ($i = 0; $i -lt 18; $i++) { $d = New-Object Windows.Shapes.Ellipse; $d.Fill = $firca; $c = 240 + $z.Next(140); Parca $d $c $c ($i * [Math]::PI / 9 + $z.NextDouble() * 0.3) (20 + $z.Next(80)) (150 + $z.Next(330)) 0.35 1.7 0.75 (1300 + $z.Next(500)) ($an + $z.Next(70)) }
    for ($i = 0; $i -lt 30; $i++) { $d = New-Object Windows.Shapes.Rectangle; $d.RadiusX = $d.RadiusY = 3; $d.Fill = $Halka.Children[$i * 4].Stroke; Parca $d (12 + $z.Next(16)) 9 (($i * 12 - 90) * [Math]::PI / 180) 145 (330 + $z.Next(260)) 1 0.3 1 (650 + $z.Next(300)) $an }
    $d = New-Object Windows.Shapes.Ellipse; $d.Fill = $firca; Parca $d 340 340 0 0 0 0.5 2.6 1 420 $an
    Olcekle $Sahne 1.5 200 -Gecikme $an; Canlandir $Sahne $Saydamlik 0 160 -Gecikme $an; Canlandir $KYazi $Saydamlik 0 160 -Gecikme ($an - 60); Canlandir $KLogo $Saydamlik 0 160 -Gecikme ($an - 60)
    Canlandir $KFon $Saydamlik 0 800 -Gecikme ($an + 160); Olcekle $Govde 1 900 0.93 -Gecikme $an
    $kirp = New-Object Windows.Media.RectangleGeometry; $Nabiz.Clip = $kirp
    $r = New-Object Windows.Media.Animation.RectAnimation ([Windows.Rect]::new(0, 0, 1, 60)), ([Windows.Rect]::new(0, 0, 4000, 60)), ([Windows.Duration][TimeSpan]::FromMilliseconds(3600)); $r.BeginTime = [TimeSpan]::FromMilliseconds($an + 500)
    $kirp.BeginAnimation([Windows.Media.RectangleGeometry]::RectProperty, $r)
    $script:perde.Start()
}
$CamRengi = [Windows.Media.GradientStop]::ColorProperty
$w.Add_ContentRendered({
    if ($script:asama -ne 'bekliyor') { return }
    $script:asama = 'aciliyor'; $script:acilis = [Diagnostics.Stopwatch]::StartNew()
    # Acilis oynarken ilk menunun taramasi arka planda baslar.
    MenuTara
    $zipla = New-Object Windows.Media.Animation.BackEase; $zipla.Amplitude = 0.45
    Olcekle $Sahne 1 750 0 -Yumusak $zipla; Canlandir $KYazi $Saydamlik 1 400 0 -Gecikme 550; Canlandir $KLogo $Saydamlik 1 450 0 -Gecikme 250
    [void]$Cember.Focus()
    if (!$Animasyon) { return }
    foreach ($h in @($KaymaX, 34, 1150), @($KaymaY, 24, 780)) {   # arar gibi gezinir
        $a = New-Object Windows.Media.Animation.DoubleAnimation (-$h[1]), $h[1], ([Windows.Duration][TimeSpan]::FromMilliseconds($h[2]))
        $a.AutoReverse = $true; $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever; $a.EasingFunction = New-Object Windows.Media.Animation.SineEase; $a.EasingFunction.EasingMode = 'EaseInOut'
        $Mercek.RenderTransform.BeginAnimation($h[0], $a)
    }
    # Cam logonun renkleri arasinda dolasir.
    foreach ($h in @($Cam1, 200), @($Cam2, 105)) {
        $a = New-Object Windows.Media.Animation.ColorAnimationUsingKeyFrames; $a.Duration = [Windows.Duration][TimeSpan]::FromMilliseconds(2400); $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
        foreach ($i in 0, 1, 2, 3) { $r = @(@(18, 190, 202), @(246, 178, 62), @(214, 58, 54), @(18, 190, 202))[$i]; [void]$a.KeyFrames.Add((New-Object Windows.Media.Animation.LinearColorKeyFrame ([Windows.Media.Color]::FromArgb($h[1], $r[0], $r[1], $r[2])), ([Windows.Media.Animation.KeyTime]::FromPercent($i / 3)))) }
        $h[0].BeginAnimation($CamRengi, $a)
    }
    Olcekle $Nefes 1.45 2200 1 -Surekli; Canlandir $Nefes $Saydamlik 0 2200 0.7 -Surekli
})
function RaporYaz {
    ConvertTo-Json @($satirlar | Where-Object { !$_.Arac }) -Depth 3 | Set-Content (Join-Path $KayitKlasoru 'son-tarama.json') -Encoding UTF8
    $m = @((Cevir "OSysDoc raporu - $(Get-Date -Format 'dd.MM.yyyy HH:mm')"), $script:ozet)
    foreach ($g in $satirlar | Where-Object { !$_.Arac } | Group-Object Kategori) { $m += '', "== $(Cevir $g.Name)"; foreach ($x in $g.Group) { $m += "[$(Goster $x.Derece)$(if ($x.Tur -eq 'Kilitli') { ", $(Cevir 'kilitli')" })$(if ($x.Gizli) { ", $(Cevir 'yoksayıldı')" })] $($x.YAd): $($x.YBulgu)"; if ($x.Komut) { $m += "      $($x.Komut)" } } }
    $m | Set-Content (Join-Path $KayitKlasoru 'son-rapor.txt') -Encoding UTF8
}
# Ayni veriyi paylasan veya birlikte calismamasi gereken kontroller tek iscide sirayla yurur.
$BirlikteYuruyen = @('DiskKlasor','DiskDosya','Kopya'), @('Dism','DerinDism','DerinSfc','DerinDisk')
function TaramaBaslat([string[]]$Idler, $Sonra) {
    $kuyruk = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'; $isler = New-Object 'Collections.Concurrent.ConcurrentQueue[object]'
    $gruplu = @(foreach ($b in $BirlikteYuruyen) { $x = @($b | Where-Object { $_ -in $Idler }); if ($x) { , $x } }); $tek = @($Idler | Where-Object { $_ -notin $BirlikteYuruyen[0] -and $_ -notin $BirlikteYuruyen[1] })
    # Uzun surenler once baslar; boylece isciler ayni anda biter.
    foreach ($x in @($gruplu) + @($tek | Sort-Object { SureAl $_ } -Descending)) { $isler.Enqueue([string[]]@($x)) }
    $adet = [Math]::Min(4, $isler.Count)
    $isciler = @(for ($i = 0; $i -lt $adet; $i++) {
        $ps = [powershell]::Create()
        [void]$ps.AddScript({ param($dosya, $isler, $kuyruk, $no)
            . $dosya
            if ($no -and (HavuzKosuyorMu)) { return }   # havuz kosarken tek isci calisir
            $is = $null
            while ($isler.TryDequeue([ref]$is)) {
                foreach ($id in $is) {
                    $k = $Kontroller | Where-Object { $_.Id -eq $id }
                    $kuyruk.Enqueue(@{ Basla = $k.Ad; Id = $id })
                    $kuyruk.Enqueue(@{ Id = $id; Sonuc = @(Invoke-Kontrol $k) })
                }
            }
        }).AddArgument((Join-Path $PSScriptRoot 'Kontroller.ps1')).AddArgument($isler).AddArgument($kuyruk).AddArgument($i)
        @{ PS = $ps; Is = $ps.BeginInvoke() }
    })
    $bu = @{ Isciler = $isciler; Idler = $Idler; Kuyruk = $kuyruk; Sonra = $Sonra; Biten = 0; Toplam = [double]($Idler | ForEach-Object { SureAl $_ } | Measure-Object -Sum).Sum; Ad = '' }; $script:tarama.Add($bu)
    $saglik = @($Kontroller | Where-Object { !$_.Arac -and ($script:taranan.Contains($_.Id) -or $_.Id -in $script:tarama.Idler) }); $script:nabizAdet = $saglik.Count
    $bu.Dolu = $script:nabizSayisi -ge $script:nabizAdet   # cizginin tamami bu taramadan once cizilmis mi
    Guncelle
}
# Ayni kontrolun eski satirlarinin yerine yenilerini koyar. Once Acil, sonra Dikkat, Bilinmiyor ve en altta Saglam durur; ayni derecede kontrol sirasi gecerlidir.
$DereceSirasi = @{ 'Kötü' = 0; 'Orta' = 1; 'Bilinmiyor' = 2; 'İyi' = 4 }   # araclar 3
function SiraVer($o) {
    $d = if (!$o.Arac -and $DereceSirasi.ContainsKey($o.Derece)) { $DereceSirasi[$o.Derece] } else { 3 }; $o.Sira = $d * 1000 + $KontrolSirasi[$o.Id]
    if ($o.Arac -and $o.Gizli) { $o.Sira += 500; $o.Grup = $(if ($o.Id -in $YerIdleri) { 'Yoksayılan klasör ve dosyalar' } else { 'Yoksayılan güncellemeler' }); $o.YGrup = Cevir $o.Grup } elseif ($o.Arac) { $o.Grup = $o.Kategori; $o.YGrup = $o.YKategori } else { $o.Grup = $o.Derece; $o.YGrup = Goster $o.Derece }
}
function SatirKoy([string]$Id, $Yeni) {
    $isaretli = @($satirlar | Where-Object { $_.Id -eq $Id -and $_.Secili } | ForEach-Object { Anahtar $_ })
    for ($i = $satirlar.Count - 1; $i -ge 0; $i--) { if ($satirlar[$i].Id -eq $Id) { $satirlar.RemoveAt($i) } }
    $onceki = -1; $no = 0
    foreach ($y in $Yeni) { $o = [Satir]::new(); $o.No = $no++; foreach ($p in $y.PSObject.Properties) { $o.($p.Name) = $p.Value }; $o.Eylem = $o.Dugme; if (!$o.Eylem) { $o.Dugme = $o.Tur }; GizliIsaretle $o; $o.YAd = Cevir $o.Ad; $o.YBulgu = Cevir $o.Bulgu; $o.YKategori = Cevir $o.Kategori; $o.YDerece = Cevir $o.Derece; $o.YDugme = Cevir $o.Dugme
        SiraVer $o
        if ($o.Sira -ne $onceki) { $yer = 0; $onceki = $o.Sira }; while ($yer -lt $satirlar.Count -and $satirlar[$yer].Sira -le $o.Sira) { $yer++ }
        $o.Secili = $o.Komut -and (Anahtar $o) -in $isaretli; $satirlar.Insert($yer++, $o) }
}
# Bir menunun kontrolleri. Internete soran surucu sorgusu ve Temizlik yalniz kendi menusunde taranir; Disk kendi dugmesini bekler.
function MenuIdleri([string]$Menu) {
    @($Kontroller | Where-Object {
        if ($_.Istek -or $_.Derin -or $_.Sorulunca) { $false }
        elseif ($AracMenusu[$Menu]) { $_.Arac -and $_.Kategori -like $AracMenusu[$Menu] }
        elseif ($_.Arac) { $false }
        elseif ($Menu -eq 'Sürücüler') { $_.Kategori -like 'Sürücü*' }
        elseif ($Menu -eq 'Temizlik') { $_.Kategori -like 'Temizlik*' }
        else { $_.Id -ne 'SurucuGuncel' -and $_.Kategori -notlike 'Temizlik*' }
    } | ForEach-Object Id)
}
function TaranmaDurumu([string]$Menu) {   # bekliyor, suruyor, bitti
    $l = if ($Menu -eq 'Disk') { @($Kontroller | Where-Object { $_.Istek } | ForEach-Object Id) } else { MenuIdleri $Menu }
    if (@($l | Where-Object { $_ -in $script:tarama.Idler })) { 'suruyor' } elseif (@($l | Where-Object { !$script:taranan.Contains($_) })) { 'bekliyor' } else { 'bitti' }
}
# Secilen menunun bu oturumda taranmamis kontrollerini arka planda tarar.
function MenuTara {
    if ($script:onarim -or $script:sira.Count) { return }
    $script:menuBekliyor = $false
    $idler = @(MenuIdleri $script:secim | Where-Object { !$script:taranan.Contains($_) -and $_ -notin $script:tarama.Idler })
    if ($idler) { TaramaBaslat $idler { TaramaYazisi } }
}
function TaramaYazisi {
    $eksik = @('Sürücüler','Temizlik' | Where-Object { (TaranmaDurumu $_) -eq 'bekliyor' })
    $Durum.Text = Cevir ("Tarama bitti ($(Get-Date -Format HH:mm))." + $(if ($eksik) { " $($eksik -join ' ve ') menüsü açılınca taranır." } elseif (!$script:taranan.Contains('DerinSfc')) { ' SFC, ayrıntılı DISM ve disk taraması yalnızca Derin Tara ile yapılır.' }))
    RaporYaz
}
function TumTarama([bool]$Derin) {
    TaramaBaslat @($Kontroller | Where-Object { !$_.Istek -and !$_.Sorulunca -and ($Derin -or !$_.Derin) } | ForEach-Object Id) { TaramaYazisi }
}
# Havuz kosarken yeniden baslatma, ag veya servis onarimi o aksamki kosuyu bozabilir.
function HavuzEngeli {
    if (!(HavuzKosuyorMu)) { return $false }
    $script:sira.Clear(); Guncelle; $Durum.Text = Cevir 'Tahmin havuzu şu an koşuyor; onarımlar koşu bitene kadar kilitli. Bitince tekrar dene.'
    $true
}
# Kosu veya donem bittiginde (ya da kosu basladiginda) kilitli satirlari kendiliginden yeniler.
function HavuzDurumu { "kosu=$(HavuzKosuyorMu) donem=$(HavuzKilidiAktif)" }
$script:havuzDurumu = ''; $script:sonrakiBakis = Get-Date
function HavuzuIzle {
    $script:sonrakiBakis = (Get-Date).AddSeconds(30)
    $yeni = HavuzDurumu
    if ($yeni -eq $script:havuzDurumu -or !$script:havuzDurumu) { $script:havuzDurumu = $yeni; return }
    $script:havuzDurumu = $yeni
    TaramaBaslat @(@('Havuz') + @($satirlar | Where-Object { $_.Tur -eq 'Kilitli' -and $_.Kategori -notlike 'Disk:*' } | ForEach-Object Id) | Select-Object -Unique) {
        $Durum.Text = Cevir $(if ($script:havuzDurumu -like 'kosu=True*') { 'Havuz koşusu başladı; onarımlar koşu bitene kadar kilitli.' }
            elseif ($script:havuzDurumu -like '*donem=False') { 'Havuz dönemi bitti; tüm kilitler kalktı.' }
            else { 'Havuz koşusu bitti; onarımlar yeniden açık.' })
        RaporYaz
    }
}
# Onarim penceresi gizli acilir, sonra listenin alt yarisina yerlestirilir. Gercek konsol oldugu icin soru soran ve ilerleme gosteren komutlar da calisir.
$script:konsol = [IntPtr]::Zero; $script:konsolOlcusu = ''
function KonsolYerlestir {
    if ($script:konsol -eq [IntPtr]::Zero) {
        $h = [IntPtr]::Zero; $no = 0
        while (($h = $dwm::FindWindowExW([IntPtr]::Zero, $h, 'ConsoleWindowClass', [IntPtr]::Zero)) -ne [IntPtr]::Zero) { [void]$dwm::GetWindowThreadProcessId($h, [ref]$no); if ($no -eq $script:onarim.Surec.Id) { break } }
        if ($h -eq [IntPtr]::Zero) { return }
        # Basligi degisene kadar beklenir: ondan once zemin mavidir. Degismezse 3 saniye sonra yine yerlestirilir.
        $yazi = New-Object Text.StringBuilder 300; [void]$dwm::GetWindowTextW($h, $yazi, 300); if ("$yazi" -notlike '*OSysDoc - *' -and ((Get-Date) - $script:onarim.Surec.StartTime).TotalSeconds -lt 3) { return }
        $script:konsol = $h; $script:konsolStili = $dwm::GetWindowLongW($h, -16); $script:konsolOlcusu = ''
        # Cerceve kalkar, cocuk pencere olur.
        [void]$dwm::SetWindowLongW($h, -16, ($script:konsolStili -band 0x7F30FFFF) -bor 0x40000000)
        if ($dwm::SetParent($h, (New-Object Windows.Interop.WindowInteropHelper $w).Handle) -eq [IntPtr]::Zero) { KonsolBirak; return }
        $KonsolBaslik.Text = Cevir "$(if ($script:onarim.Satir.Arac) { $script:onarim.Satir.Eylem } else { 'Onarılıyor' }): $($script:onarim.Satir.Ad)"; $KonsolDurdur.IsEnabled = $true
        if (!$KonsolSatiri.Height.IsStar) { $KonsolSatiri.Height = '*'; Canlandir $KonsolPaneli ([Windows.UIElement]::OpacityProperty) 1 250 0; $w.UpdateLayout() }
        $Liste.ScrollIntoView($script:onarim.Satir)
        if ($w.IsActive) { [void]$dwm::SetFocus($h) }
    }
    if ($script:konsol -eq [IntPtr]-1) { return }
    $o = [Windows.PresentationSource]::FromVisual($w).CompositionTarget.TransformToDevice; $a = $KonsolYeri.TransformToAncestor($w).Transform([Windows.Point]::new(0, 0))
    $y = [int[]]@(($a.X * $o.M11), ($a.Y * $o.M22), ($KonsolYeri.ActualWidth * $o.M11), ($KonsolYeri.ActualHeight * $o.M22))
    if ("$y" -ne $script:konsolOlcusu) { $script:konsolOlcusu = "$y"; [void]$dwm::SetWindowPos($script:konsol, [IntPtr]::Zero, $y[0], $y[1], $y[2], $y[3], 0x74) }
}
# Konsolu yeniden ayri pencere yapar: program kapanirken suren onarim gorunur kalsin.
function KonsolBirak {
    if ($script:konsol -in [IntPtr]::Zero, [IntPtr]-1) { return }
    [void]$dwm::SetParent($script:konsol, [IntPtr]::Zero); [void]$dwm::SetWindowLongW($script:konsol, -16, $script:konsolStili)
    [void]$dwm::SetWindowPos($script:konsol, [IntPtr]::Zero, 80, 80, 1000, 520, 0x74); $script:konsol = [IntPtr]-1
}
$KonsolDurdur.Add_Click({ if ($script:onarim -and $script:konsol -ne [IntPtr]::Zero) { [void]$dwm::PostMessageW($script:konsol, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) } })
# Komutu gorunur bir pencerede calistirir. Calisan dosya Kayitlar klasorunde kalir.
function OnarimBaslat($s) {
    if (HavuzEngeli) { return }
    $nokta = ''
    if (!$script:noktaTamam -and $s.Id -notin 'GeriYukleme','Kopya','BellekProgram','DiskKlasor','DiskDosya' -and !$Yoneticisiz) {
        $nokta = @"
Write-Host $(Tirnak (Cevir 'Geri yükleme noktası oluşturuluyor (Windows günde en fazla bir tane oluşturur)...')) -ForegroundColor Cyan
try { Checkpoint-Computer -Description 'OSysDoc' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop }
catch {
    Write-Host ($(Tirnak (Cevir 'Oluşturulamadı: {0}')) -f `$_.Exception.Message) -ForegroundColor Yellow
    if ((Read-Host $(Tirnak (Cevir 'Geri yükleme noktası olmadan devam edilsin mi? (E/H)'))) -notmatch '^[eEyYjJoOsSдД]') { exit 3 }
}
"@
    }
    $betik = Join-Path $KayitKlasoru ("onarim-{0:yyyyMMdd-HHmmss-fff}-{1}.ps1" -f (Get-Date), $s.Id)
    # Mavi (5) ve siyah (0) zemin yalniz bu pencerede koyu gri olur (KonsolYeri ile ayni), sonuk yazi (8) biraz acilir.
    $icerik = @"
Write-Host -NoNewline "`$([char]27)]4;0;rgb:26/29/2d`$([char]7)`$([char]27)]4;5;rgb:26/29/2d`$([char]7)`$([char]27)]4;8;rgb:9a/a0/a7`$([char]7)"
`$Host.PrivateData.ProgressBackgroundColor = 'Black'; `$Host.PrivateData.ProgressForegroundColor = 'Cyan'
`$Host.UI.RawUI.WindowTitle = $(Tirnak "OSysDoc - $(Cevir $(if ($s.Arac) { 'İşlem' } else { 'Onarım' }))")
Start-Sleep -Milliseconds 600   # once pencere yerlessin; yazilar cikarken boyutu degisirse satirlar kayar
$nokta
Write-Host $(Tirnak (Cevir "$(if ($s.Arac) { $s.Eylem } else { "Onarılıyor" }): $($s.Ad)")) -ForegroundColor Cyan
Write-Host $(Tirnak $s.Komut) -ForegroundColor DarkGray
$(OnarimMetni $s.Komut ([IO.Path]::ChangeExtension($betik, 'txt')))
Write-Host $(Tirnak (Cevir 'Komut bitti; sonuç programda denetlenecek. Pencere 5 saniye sonra kapanır.')) -ForegroundColor Cyan
Start-Sleep 5
exit 0
"@
    [IO.File]::WriteAllText($betik, $icerik, (New-Object Text.UTF8Encoding $true))
    $arg = "-NoProfile -ExecutionPolicy Bypass -File `"$betik`""
    try { $surec = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList $arg }
    # .exe iliskisi bozukken Windows kabugu program acamaz; cmd kabuga sormadan acar.
    catch { $surec = Start-Process cmd.exe -NoNewWindow -PassThru -ArgumentList "/c start `"OSysDoc`" /wait powershell.exe $arg" }
    $null = $surec.Handle   # tutulmazsa ExitCode okunamaz
    $script:onarim = @{ Surec = $surec; Satir = $s; Kayit = [IO.Path]::ChangeExtension($betik, 'txt') }
    $Durum.Text = Cevir ("$(if ($s.Arac) { $s.Eylem } else { "Onarılıyor" }): $($s.Ad)$(if ($script:sira.Count) { " (sırada $($script:sira.Count) onarım daha var)" })")
    Guncelle
}
function SiradakiniBaslat {
    # Yeniden baslatma en sona kalir; yoksa ardindan gelen onarim yarida kesilir.
    $k = @(@($script:sira -notlike 'shutdown*') + @($script:sira -like 'shutdown*'))[0]
    [void]$script:sira.Remove($k)
    # Onceki onarimla duzelen veya bu arada yoksayilan satir atlanir.
    $s = $satirlar | Where-Object { $_.Tur -in 'Onar','Sıradan çıkar' -and !$_.Gizli -and (Anahtar $_) -eq $k } | Select-Object -First 1
    if ($s.Id -eq 'Kopya') {
        # Siradaki butun kopyalar tek pencerede silinir.
        $l = @($s) + @($satirlar | Where-Object { $_.Id -eq 'Kopya' -and $script:sira.Contains((Anahtar $_)) })
        foreach ($x in $l) { [void]$script:sira.Remove((Anahtar $x)) }
        $t = [Satir]::new(); $t.Id = 'Kopya'; $t.Arac = $true; $t.Eylem = 'Sil'; $t.Ad = if ($l.Count -eq 1) { $s.Ad } else { "$($l.Count) kopya dosya" }; $t.Komut = $l.Komut -join "`n"; $s = $t
    }
    if ($s) { OnarimBaslat $s } else { SonuclariGoster; Guncelle }
}
# Onarimlar bitince ozet: tek onarim duzeldiyse alt satirdaki yazi yeter, pencere acilmaz.
$script:sonuclar = New-Object Collections.Generic.List[object]; $SonucDosyasi = Join-Path $KayitKlasoru 'onarim-sonuclari.txt'
function SonuclariGoster {
    $l = @($script:sonuclar | Sort-Object { $_.Iyi }); $script:sonuclar.Clear()
    if ($l.Count -lt 2 -and !($l | Where-Object { !$_.Iyi })) { return }
    $script:sonucMetni = @(foreach ($r in $l) { "$([char]$(if ($r.Iyi) { 0x2714 } elseif ($r.Durum -like 'Yeniden*') { 0x21BB } else { 0x2716 })) $(Cevir $r.Ad): $(Cevir $r.Durum)"; foreach ($x in $r.Sebep, $r.Oneri) { if ($x) { "   $(Cevir $x)" } } }) -join "`n"
    $script:sonucBasligi = "$(@($l | Where-Object Iyi).Count) / $($l.Count) $(if ($l.Id -contains 'ProgGuncel') { 'güncelleme tamamlandı' } elseif (!($l.Id | Where-Object { $_ -notin $YerIdleri })) { 'öge silindi' } else { 'onarım düzeldi' })"
    $script:sonucAciklama = if ($script:sonucBasligi -like '*öge silindi') { 'Silinenler Geri Dönüşüm Kutusu''nda; yer, kutuyu boşaltınca açılır.' } else { 'Onarımdan sonra her biri yeniden tarandı.' }
    # Zamanlayicinin icinde kutu acilmaz; yoksa pencere beklemede kalir.
    [void]$w.Dispatcher.BeginInvoke([Action]{ [void](Sor $script:sonucBasligi $script:sonucAciklama $script:sonucMetni 'Tamam' -Tek) })
}
function OnarimBitti {
    $s = $script:onarim.Satir; $kod = $script:onarim.Surec.ExitCode; $script:sonKayit = OnarimKaydi $script:onarim.Kayit; $script:onarim = $null; $script:konsol = [IntPtr]::Zero; $KonsolDurdur.IsEnabled = $false
    if ($s.Komut -like 'shutdown*') { $script:sira.Clear() }
    # Kayit varken 1: pencere kapatilmadi, komut hatayla durdu. Yeniden taranir ve sebebi yazilir.
    $script:sonDurdu = $kod -eq 1 -and $script:sonKayit
    if ($kod -ne 0 -and !$script:sonDurdu) {
        SonuclariGoster; $kalan = $script:sira.Count; $script:sira.Clear(); Guncelle; NabizCiz
        $Durum.Text = Cevir ($(if ($kod -eq 3) { 'Onarım iptal edildi; hiçbir şey değişmedi.' } else { "Onarım penceresi tamamlanmadan kapandı: $($s.Ad)." }) + $(if ($kalan) { " Sıradaki $kalan onarım da iptal edildi." }))
        return
    }
    if ($s.Id -eq 'Kopya') {
        # Butun diski yeniden taramak yerine silinen dosyalarin satirlari kaldirilir.
        $n = 0; for ($i = $satirlar.Count - 1; $i -ge 0; $i--) { if ($satirlar[$i].Id -eq 'Kopya' -and ![IO.File]::Exists($satirlar[$i].Ad)) { $satirlar.RemoveAt($i); $n++ } }
        Guncelle; $Durum.Text = Cevir "$n kopya Geri Dönüşüm Kutusu'na gönderildi."; return
    }
    if ($s.Id -in $YerIdleri) {
        # Silinenin ve icindekilerin satirlari kalkar; butun disk yeniden taranmaz.
        $oldu = !(Test-Path -LiteralPath $s.Ad); if ($oldu) { for ($i = $satirlar.Count - 1; $i -ge 0; $i--) { if (($satirlar[$i].Derece -in 'Klasör','Dosya' -or $satirlar[$i].Id -eq 'Kopya') -and (Icinde $satirlar[$i].Ad $s.Ad)) { $satirlar.RemoveAt($i) } } }
        $r = [pscustomobject]@{ Id = $s.Id; Ad = $s.Ad; Iyi = $oldu; Durum = $(if ($oldu) { 'Silindi' } else { 'Silinmedi' }); Sebep = $(if (!$oldu) { "$($script:sonKayit.Durma)$(if (!$script:sonKayit.Durma) { $script:sonKayit.Hata })" }); Oneri = '' }
        $script:sonuclar.Add($r); if (!$script:sira.Count) { SonuclariGoster }
        Guncelle; $Durum.Text = Cevir $(if ($oldu) { "Geri Dönüşüm Kutusu'nda: $($s.Ad). Yer, kutuyu boşaltınca açılır." } else { "Silinmedi: $($s.Ad)" }); return
    }
    if ($s.Id -notin 'GeriYukleme','BellekProgram') { $script:noktaTamam = $true }
    $z = @{}; foreach ($p in (JsonOku $OnarimDosyasi).PSObject.Properties) { $z[$p.Name] = $p.Value }
    $z[$s.Id] = (Get-Date).ToString('s'); $z | ConvertTo-Json | Set-Content $OnarimDosyasi -Encoding UTF8
    $script:sonOnarilan = $s
    TaramaBaslat @($s.Id; if ($s.Id -in 'Programlar','Parcalar') { 'Kalinti', 'RegArtik' }; if ($s.Id -eq 'Proxy') { 'Internet' }; if ($s.Id -in 'ProgGuncel' -and $script:taranan.Contains('Programlar')) { 'Programlar' }; if ($s.Id -ne 'GeriAl' -and $script:taranan.Contains('GeriAl')) { 'GeriAl' }) {
        $o = $script:sonOnarilan
        $suren = @($satirlar | Where-Object { $_.Id -eq $o.Id -and $_.Ad -eq $o.Ad -and $(if ($o.Arac) { $_.Eylem -eq $o.Eylem } else { $_.Derece -ne 'İyi' -or $_.Komut }) })
        $kalan = @($satirlar | Where-Object { $_.Id -eq 'Kalinti' -and $_.Ad -eq "Kalıntı: $($o.Ad)" })
        $r = if (!$o.Arac -or $o.Id -eq 'ProgGuncel') { OnarimSonucu $o.Id $o.Ad $o.Komut $script:sonKayit ([bool]$suren) ([bool]$script:sonDurdu) }; if ($r) { $suren = !$r.Iyi }
        $Durum.Text = Cevir $(if ($o.Arac) { if ($suren) { "Komut çalıştı ama değişmedi: $($o.Ad)" } else { "Tamamlandı ($($o.Eylem)): $($o.Ad)$(if ($kalan) { '. Geride kalanlar Temizlik menüsünde.' })" } }
            elseif ($suren) { "Komut çalıştı ama sorun sürüyor: $($o.Ad)" } else { "Onarıldı ve yeniden kontrol edildi: $($o.Ad)" })
        if ($r) {
            $script:sonuclar.Add($r)
            Add-Content -LiteralPath $SonucDosyasi "$(Get-Date -Format 'dd.MM.yyyy HH:mm') | $($r.Id) | $(Cevir $r.Ad) | $(Cevir $r.Durum) | $(Cevir $r.Sebep)" -Encoding UTF8
        }
        if (!$script:sira.Count) { SonuclariGoster }
        RaporYaz
    }
}
# Koyu onay kutusu. Esc veya Vazgeç: $false.
function Sor([string]$BaslikYazi, [string]$Metin, [string]$KomutYazi, [string]$EvetYazi, [switch]$Tek) {
    [xml]$x = XamlCevir @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Onay" Width="540" SizeToContent="Height" WindowStyle="None" ResizeMode="NoResize" AllowsTransparency="True" Background="Transparent" ShowInTaskbar="False"
        WindowStartupLocation="CenterOwner" Foreground="#E8E8E8" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13">
  <Border Background="#33363A" BorderBrush="#565B61" BorderThickness="1" CornerRadius="10" Padding="24,20,24,20"><StackPanel>
    <TextBlock x:Name="B" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="19" FontWeight="SemiBold" TextWrapping="Wrap"/>
    <TextBlock x:Name="M" Foreground="#C9CDD2" TextWrapping="Wrap" Margin="0,8,0,0"/>
    <Border x:Name="KK" Background="#232528" CornerRadius="6" Padding="12,9" Margin="0,14,0,0"><ScrollViewer MaxHeight="260" VerticalScrollBarVisibility="Auto"><TextBlock x:Name="K" FontFamily="Consolas" FontSize="12" Foreground="#C9CDD2" TextWrapping="Wrap"/></ScrollViewer></Border>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,20,0,0">
      <Button x:Name="Hayir" Content="Vazgeç" IsCancel="True" MinWidth="100" Margin="0,0,8,0"/><Button x:Name="Evet" IsDefault="True" Background="#26759B" Foreground="White" MinWidth="100"/>
    </StackPanel>
  </StackPanel></Border>
</Window>
"@
    $kutu = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $x))
    $kutu.Resources = $w.Resources; $kutu.Owner = $w
    $kutu.FindName('B').Text = Cevir $BaslikYazi; $kutu.FindName('M').Text = Cevir $Metin; $kutu.FindName('K').Text = $KomutYazi; $kutu.FindName('Evet').Content = Cevir $EvetYazi
    if (!$KomutYazi) { $kutu.FindName('KK').Visibility = 'Collapsed' }
    if ($Tek) { $kutu.FindName('Hayir').Visibility = 'Collapsed' }
    $kutu.FindName('Evet').Add_Click({ $kutu.DialogResult = $true }.GetNewClosure())
    Canlandir $w.Content ([Windows.UIElement]::OpacityProperty) 0.45 160
    Canlandir $kutu.Content ([Windows.UIElement]::OpacityProperty) 1 160 0
    $yanit = $kutu.ShowDialog()
    Canlandir $w.Content ([Windows.UIElement]::OpacityProperty) 1 160
    $yanit -eq $true
}

$Cember.Add_Click({ if ($script:asama -eq 'aciliyor') { Patlat } })
$ListeTara.Add_Click({
    if (SikayetAcik) { SikayetBak $script:sikayet.Id; return }
    if ($script:secim -eq 'Disk') {
        # Diski okumak havuz kosusunu yavaslatmasin.
        if (HavuzEngeli) { return }
        $idler = @($Kontroller | Where-Object { $_.Istek } | ForEach-Object Id)
        TaramaBaslat $idler { $Durum.Text = Cevir "Disk analizi bitti ($(Get-Date -Format HH:mm)). Program, oyun, proje ve yedek klasörlerinde kopya aranmadı." }
        return
    }
    $idler = @(if ($script:secim -eq 'Sürücüler') { $Kontroller | Where-Object { $_.Kategori -like 'Sürücü*' -and !$_.Derin } | ForEach-Object Id } else { $script:sayfa | ForEach-Object Id | Select-Object -Unique })
    if (!$idler) { return }
    TaramaBaslat $idler { $Durum.Text = Cevir "Liste yeniden tarandı ($(Get-Date -Format HH:mm))."; RaporYaz }
})
$HepsiniSec.Add_Click({
    if (SikayetAcik) { SikayetKapat; return }
    $l = @($satirlar | Where-Object { (Gorunur $_) -and (Topluca $_) }); $sec = $l.Secili -contains $false
    foreach ($x in $l) { $x.Secili = $sec }
    $gorunum.Refresh(); Guncelle
})
$HizliTara.Add_Click({ TumTarama $false })
$DerinTara.Add_Click({ TumTarama $true })
$Ara.Add_TextChanged({ $AraIpucu.Visibility = if ($Ara.Text) { 'Hidden' } else { 'Visible' }; $script:aranan = AramaSade $Ara.Text.Trim(); foreach ($x in $satirlar) { if ($x.Liste) { $x.Acik = $script:aranan -and (AramaSade "$($x.Liste)").Contains($script:aranan) } }; $gorunum.Refresh(); Guncelle
    # Aranan bu sekmede yoksa bulundugu sekme acilir.
    if ($script:aranan -and $script:sekme -and $script:sayfa -and !$Liste.Items.Count) { ($SekmeSeridi.Children | Where-Object { $s = $_.Tag; $_.Visibility -eq 'Visible' -and ($script:sayfa | Where-Object { SekmeSatiri $_ $s }) } | Select-Object -First 1).IsChecked = $true }
})
$Ara.Add_KeyDown({ param($g, $e) if ($e.Key -eq 'Escape') { $Ara.Clear() } })
$Kayitlar.Add_Click({ Start-Process explorer.exe "`"$KayitKlasoru`"" })
$SorunBildir.Add_Click({
    $r = "``````text`r`n$(SorunRaporu $satirlar @(Get-Content -LiteralPath $SonucDosyasi -Encoding UTF8 -Tail 10 -ErrorAction SilentlyContinue | Where-Object { !(KilitliMi $_) }))`r`n``````"
    if (Sor 'Sorun Bildir' 'Rapor panoya kopyalanır ve GitHub''da yeni bir kayıt sayfası açılır. Yaşadığın sorunu yaz, raporu altına yapıştır. GitHub hesabı gerekir ve yazılanları herkes görür. Aşağıda kişisel bir şey kaldıysa göndermeden önce sil.' $r 'Kopyala ve Aç') {
        try { [Windows.Clipboard]::SetText($r); Start-Process explorer.exe 'https://github.com/jack0356/OSysDoc/issues/new'; $Durum.Text = Cevir 'Rapor panoda; açılan sayfaya yapıştır.' } catch { $Durum.Text = Cevir "Açılamadı: $($_.Exception.Message)" }
    }
})
function HaftalikYaz { $script:haftalikAcik = HaftalikAcik; $Haftalik.Content = Cevir "Haftalık Kontrol: $(if ($script:haftalikAcik) { 'Açık' } else { 'Kapalı' })" }
$Haftalik.Add_Click({
    try {
        if ($script:haftalikAcik) { HaftalikAyarla $false; $m = 'Haftalık kontrol kapatıldı.' }
        elseif (Sor 'Haftalık Kontrol' 'Her pazar 12:00''de, bilgisayar kapalıysa açılınca, birkaç dakikalık bir tarama yapar. Hiçbir şeyi onarmaz; yalnız yeni bir sorun varsa Windows bildirimi gösterir. Tarama dışında çalışmaz.' '' 'Etkinleştir') {
            # Bugun bilinen sorunlar ilk bildirimde yeniden sayilmaz.
            ConvertTo-Json -InputObject @($satirlar | Where-Object { !$_.Arac -and $_.Derece -in 'Orta','Kötü' } | ForEach-Object { HaftalikAnahtar $_ }) | Set-Content -LiteralPath $HaftalikDosyasi -Encoding UTF8
            HaftalikAyarla $true; $m = 'Haftalık kontrol açıldı.'
        } else { return }
        HaftalikYaz; $Durum.Text = Cevir $m
    } catch { $Durum.Text = Cevir "Haftalık kontrol ayarlanamadı: $($_.Exception.Message)" }
})
HaftalikYaz
# Dil menusu. Yazilarin hepsi degissin diye program yeniden acilir.
$BuDosya = $PSCommandPath
function YenidenAc { Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$BuDosya`"$(if ($Yoneticisiz) { ' -Yoneticisiz' })"; $w.Close() }
# Pencerenin o anki resmi uste konur, renkler altta degisir, resim soner: butun renkler ayni anda yumusakca gecer.
$TemaDugme.Add_Click({
    if ($Animasyon) {
        $o = [Windows.PresentationSource]::FromVisual($w).CompositionTarget.TransformToDevice.M11; $en = $Tuval.ActualWidth; $boy = $Tuval.ActualHeight
        $zemin = New-Object Windows.Media.DrawingVisual; $c = $zemin.RenderOpen(); $c.DrawRectangle($w.Background, $null, [Windows.Rect]::new(0, 0, $en, $boy)); $c.Close()
        $r = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int][Math]::Ceiling($en * $o)), ([int][Math]::Ceiling($boy * $o)), (96 * $o), (96 * $o), ([Windows.Media.PixelFormats]::Pbgra32)
        $r.Render($zemin); $r.Render($Tuval); $r.Freeze()
        if ($script:perdeResmi) { $Tuval.Children.Remove($script:perdeResmi) }
        $script:perdeResmi = New-Object Windows.Controls.Image; $script:perdeResmi.Source = $r; $script:perdeResmi.Stretch = 'None'; $script:perdeResmi.HorizontalAlignment = 'Left'; $script:perdeResmi.VerticalAlignment = 'Top'; $script:perdeResmi.IsHitTestVisible = $false
        [void]$Tuval.Children.Add($script:perdeResmi)
        $a = New-Object Windows.Media.Animation.DoubleAnimation 1, 0, ([Windows.Duration][TimeSpan]::FromMilliseconds(450)); $a.EasingFunction = New-Object Windows.Media.Animation.SineEase; $a.EasingFunction.EasingMode = 'EaseInOut'
        $a.Add_Completed({ $Tuval.Children.Remove($script:perdeResmi); $script:perdeResmi = $null })
    }
    $script:AcikMi = !$AcikMi; Set-Content $TemaDosyasi $(if ($AcikMi) { 'acik' } else { 'koyu' })
    TemaRenkleri; BaslikRengi
    GrupAc ($Gruplar | Where-Object { $_.Panel -ne $Serit -and $_.Panel.Visibility -eq 'Visible' })
    if ($Animasyon) { $script:perdeResmi.BeginAnimation($Saydamlik, $a) }
})
$DilDugme.Content = $Dil.ToUpperInvariant()
$DilMenusu = New-Object Windows.Controls.ContextMenu; $DilMenusu.PlacementTarget = $DilDugme; $DilMenusu.Placement = 'Top'
$DilDugme.ContextMenu = $DilMenusu; $DilDugme.Add_Click({ $DilMenusu.IsOpen = $true })
$Diller = @(@{ Kod = 'tr'; Ad = 'Türkçe' }) + @(Get-ChildItem (Join-Path $PSScriptRoot 'Diller') -Filter '??.txt' | ForEach-Object { @{ Kod = $_.BaseName; Ad = (Get-Content -LiteralPath $_.FullName -TotalCount 1 -Encoding UTF8).Trim('#', ' ') } })
foreach ($x in $Diller | Sort-Object { $_.Ad }) {
    $o = New-Object Windows.Controls.MenuItem; $o.Header = $x.Ad; $o.Tag = $x.Kod; $o.IsChecked = $x.Kod -eq $Dil; $null = $DilMenusu.Items.Add($o)
    $o.Add_Click({
        if ($this.Tag -eq $Dil) { return }
        if ($script:onarim -or $script:sira.Count) { $Durum.Text = Cevir 'Süren iş bitince dili değiştirebilirsin.'; return }
        Set-Content $DilDosyasi $this.Tag
        YenidenAc
    })
}
$MenuOgeleri[0].IsChecked = $true; GrupAc $Gruplar[0]
foreach ($g in $Gruplar) { $g.Bas.Add_Click({
    $x = $Gruplar | Where-Object Bas -eq $this
    if ($x.Panel -eq $Serit) { $MenuOgeleri[0].IsChecked = $true; GrupAc $x } else { GrupAc $x ($x.Panel.Visibility -ne 'Visible') }
    SahneSec
}) }
# Seritte secili dugmeye yeniden basmak suzgeci kaldirir, hepsi gorunur.
foreach ($b in $Serit.Children) {
    $b.ToolTip = Cevir 'Yalnızca bunları gösterir. Yeniden basınca hepsi görünür.'
    $b.Add_Click({ if ($script:yeniSecilen -ne $this) { $MenuOgeleri[0].IsChecked = $true }; $script:yeniSecilen = $null })
}
# Dar pencerede yazi ve sayi sigsin diye simgeler gizlenir.
$Serit.Add_SizeChanged({ $g = if ($Serit.ActualWidth -lt 990) { 'Collapsed' } else { 'Visible' }; foreach ($b in $Serit.Children) { $b.Content.Children[0].Visibility = $g } })
($MenuOgeleri | Where-Object Tag -eq 'Ne Sorunun Var?').Add_Click({ if ($script:sikayet) { SikayetKapat } })
foreach ($b in $MenuOgeleri) { $b.Add_Checked({
    $x = $this; if ($script:sikayet) { $script:sikayet = $null; TaramaYazisi }; $script:yeniSecilen = $this; GrupAc ($Gruplar | Where-Object { $_.Ogeler -contains $x }); SahneSec
    $script:secim = $this.Tag; $script:secilenSekme = ''; $Ara.Clear(); SekmeKur; [Windows.Controls.VirtualizingPanel]::SetIsVirtualizingWhenGrouping($Liste, [bool]$AracMenusu[$script:secim]); Sutunlar; $gorunum.Refresh(); $script:menuBekliyor = $true; Guncelle
    Canlandir $Liste ([Windows.UIElement]::OpacityProperty) 1 220 0
    Canlandir $Liste.RenderTransform ([Windows.Media.TranslateTransform]::XProperty) 0 260 24
}) }
foreach ($b in $SekmeSeridi.Children) { $b.MinWidth = 150; $b.Content.Children[1].Margin = '14,0,0,0'; $b.Add_Checked({
    if ($script:sekmeKuruluyor) { return }
    $script:sekme = $script:secilenSekme = $this.Tag; $gorunum.Refresh(); Guncelle
    if ($Liste.Items.Count) { $Liste.ScrollIntoView($Liste.Items[0]) }
    Canlandir $Liste ([Windows.UIElement]::OpacityProperty) 1 220 0
}) }
$Nabiz.Add_SizeChanged({ $script:akan = $false; NabizCiz })
# Sutunlar pencereyle birlikte genisler.
$Liste.Add_SizeChanged({ Sutunlar })
$MasaustuUyarisi = 'Bazı güncellemelerde masaüstü ve görev çubuğu kısa süre kaybolur, açık klasör pencereleri kapanır. Geri gelmezse OSysDoc yeniden açar.'
$SilmeUyarisi = 'Geri Dönüşüm Kutusu''na gider; oradan geri alabilirsin. Kutuya sığmıyorsa silinmez. Yer, kutuyu boşaltınca açılır.'
$KapatmaUyarisi = 'Program zorlanmadan kapatılır; kaydedilmemiş işin varsa sana sorar.'
# Tek onayla hepsini siraya koyar. Ayni komut birden fazla satirda varsa bir kez calisir.
function SirayaKoy($Satirlar, [string]$EvetYazi) {
    if (HavuzEngeli) { return }
    $l = @($Satirlar | Group-Object { Anahtar $_ } | ForEach-Object { $_.Group[0] })
    # Sistem korumasi once acilir; yoksa otekiler geri yukleme noktasi olmadan calisir.
    $l = @($l | Where-Object Id -eq 'GeriYukleme') + @($l | Where-Object Id -ne 'GeriYukleme')
    $m = ($l | Select-Object -First 12 | ForEach-Object { "• $(if ($_.Arac) { "$($_.Eylem): " })$($_.Ad)" }) -join "`n"
    if ($l.Count -gt 12) { $m += "`n… ve $($l.Count - 12) öge daha" }
    $m += "`n`n" + $(if (!($l.Id -ne 'Kopya')) { 'Silmeden önce birebir aynı oldukları bir kez daha denetlenir. Dosyalar Geri Dönüşüm Kutusu''na gider.' } elseif (!($l.Id -ne 'BellekProgram')) { $KapatmaUyarisi } elseif (!($l.Id | Where-Object { $_ -notin $YerIdleri })) { $SilmeUyarisi } elseif ($script:onarim) { 'Süren onarım bitince kendiliğinden başlar.' } else { 'Önce geri yükleme noktası oluşturulur.' })
    if ($l.Komut -match 'ProgramGuncelle') { $m += "`n`n$MasaustuUyarisi" }
    if ($l.Komut -like 'shutdown*') { $m += ' Yeniden başlatma en sona bırakılır.' }
    if (Sor "$($l.Count) $(if ($l.Arac -contains $true) { 'işlem' } else { 'onarım' }) sırayla çalışacak" $m '' $EvetYazi) {
        foreach ($x in $l) { $a = Anahtar $x; if (!$script:sira.Contains($a)) { $script:sira.Add($a) } }
        foreach ($x in $satirlar) { $x.Secili = $false }
        Guncelle
    }
}
$TumunuOnar.Add_Click({ SirayaKoy @($satirlar | Where-Object { $_.Toplu -and !$_.Gizli }) 'Tümünü Onar' })
$SeciliOnar.Add_Click({ SirayaKoy (Secilenler) $SeciliOnar.Content })
$Liste.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
    param($gonderen, $olay)
    $s = $olay.OriginalSource.DataContext
    if ($s -isnot [Satir]) { return }
    if ($olay.OriginalSource -is [Windows.Controls.Primitives.ToggleButton]) { return }
    elseif ($olay.OriginalSource.Tag -eq 'Gizle') { GizliDegistir $s }
    elseif ($olay.OriginalSource.Tag -eq 'Ac') { try { & ([scriptblock]::Create($s.Ac)) } catch { $Durum.Text = Cevir "Açılamadı: $($_.Exception.Message)" } }
    elseif ($s.Tur -eq 'Aç') { try { & ([scriptblock]::Create($s.Komut)) } catch { $Durum.Text = Cevir "Açılamadı: $($_.Exception.Message)" } }
    elseif (HavuzEngeli) { return }
    elseif ($s.Tur -eq 'Sıradan çıkar') { [void]$script:sira.Remove((Anahtar $s)); Guncelle; $Durum.Text = Cevir "Sıradan çıkarıldı: $($s.Ad)" }
    elseif ($script:onarim -and (Anahtar $script:onarim.Satir) -eq (Anahtar $s)) { $Durum.Text = Cevir "Bu onarım şu an çalışıyor: $($s.Ad)" }
    elseif (Sor $s.Ad "$($s.Bulgu)$(if ($s.Komut -match 'ProgramGuncelle') { "`n`n$MasaustuUyarisi" })$(if ($s.Id -eq 'BellekProgram') { "`n`n$KapatmaUyarisi" })$(if ($s.Id -in $YerIdleri) { "`n`n$SilmeUyarisi" })$(if ($script:onarim) { "`n`nSüren onarım bitince kendiliğinden başlar." })" $s.Komut $(if ($script:onarim) { 'Sıraya ekle' } elseif ($s.Arac) { $s.Eylem } else { 'Onar' })) {
        $script:sira.Add((Anahtar $s)); Guncelle
        if ($script:onarim) { $Durum.Text = Cevir "Sıraya eklendi: $($s.Ad). Şu an çalışan: $($script:onarim.Satir.Ad)" }
        elseif ($script:tarama.Count) { $Durum.Text = Cevir "Sıraya eklendi: $($s.Ad). Tarama bitince başlayacak." }
    }
})

$isaretle = [Windows.RoutedEventHandler]{
    param($gonderen, $olay)
    $k = $olay.OriginalSource
    if ($k -isnot [Windows.Controls.CheckBox]) { return }
    if ($k.DataContext -is [Satir] -and $k.DataContext.Secili -ne $k.IsChecked) { $k.DataContext.Secili = $k.IsChecked }
    Guncelle
}
foreach ($o in [Windows.Controls.Primitives.ToggleButton]::CheckedEvent, [Windows.Controls.Primitives.ToggleButton]::UncheckedEvent) { $Liste.AddHandler($o, $isaretle) }

# Sol alttaki bos alanda acik grubun bes bolumluk hikayesi sirayla oynar. Yer dar ise gizlenir; ne zaman durdugu Hareket'te.
$SahneAdlari = 'SSaglik', 'STeshis', 'SBakim', 'SSistem'; $BolumSayisi = 5; $script:oynayan = ''; $script:bolum = 1; $sahneler = @{}
$Selamlar = @{ SSaglik = 'SelamDoktor'; STeshis = 'SelamDoktor'; SBakim = 'SelamUsta'; SSistem = 'SelamTeknisyen' }; $script:selam = $false   # selam: isci su an hikayeyi birakmis el salliyor
function SahneAl {
    $ad = if ($script:selam) { $Selamlar[$script:oynayan] } else { "$($script:oynayan)$($script:bolum)" }
    if (!$sahneler[$ad]) {
        $g = [Windows.Markup.XamlReader]::Parse((RenkKaynagi ([IO.File]::ReadAllText((Join-Path $PSScriptRoot "Sahneler\$ad.xaml")))))
        $f = $g.Resources["${ad}Film"]; $sahneler[$ad] = @{ Gorsel = $g; Film = $f }
        # Durdurulunca da haber gelebilir; yalniz kendi suresini dolduran film siradakine gecirir. El sallama, balon kapanana dek yinelenir.
        $f.Add_Completed({ param($saat) if ($saat.CurrentState -eq 'Filling') { SahneBitir; if (!$script:selam) { $script:bolum = $script:bolum % $BolumSayisi + 1 }; SahneBaslat } })
    }
    $sahneler[$ad]
}
function SahneBitir { if ($script:oynayan) { $s = SahneAl; $s.Film.Stop($s.Gorsel); $SahneYeri.Content = $null } }
function SahneBaslat { $s = SahneAl; $SahneYeri.Content = $s.Gorsel; $s.Film.Begin($s.Gorsel, $true); if (!$Animasyon -or !$script:hareketli) { $s.Film.Pause($s.Gorsel) } }
function SahneSec {
    if ($script:asama -ne 'kapali') { return }
    $yer = $MenuAlani.ActualHeight - $Filtreler.ActualHeight - 14; $yeni = ''
    for ($i = 0; $i -lt $Gruplar.Count; $i++) { if ($Gruplar[$i].Ogeler.IsChecked -contains $true -and !$yeni) { $yeni = $SahneAdlari[$i] }; if ($i -and $Gruplar[$i].Panel.Visibility -eq 'Visible') { $yeni = $SahneAdlari[$i]; break } }
    if ($yer -lt 80) { $yeni = '' }
    $SahneYeri.Height = [Math]::Max(0, [Math]::Min(150, $yer)); $SahneYeri.Visibility = if ($yeni) { 'Visible' } else { 'Collapsed' }
    if ($yeni -eq $script:oynayan) { return }
    BalonKapat; SahneBitir; $script:oynayan = $yeni; $script:bolum = 1; $script:soz = 0
    if ($yeni) { SahneBaslat; Canlandir $SahneYeri $Saydamlik 1 350 0 }
}
function SahneOynat([bool]$Oynat) {
    if (!$script:oynayan -or !$Animasyon) { return }
    $s = SahneAl; if ($Oynat) { $s.Film.Resume($s.Gorsel) } else { $s.Film.Pause($s.Gorsel) }
}
# Isciye tiklayinca hikayeyi birakir, el sallar ve o anki duruma gore konusur; her tiklamada sozu degisir. Hicbir onarimi baslatmaz, yalniz menu acar.
$script:soz = 0; $script:sozMenusu = ''
function Sozler {   # (metin, acilacak menu)
    $acil = @($satirlar | Where-Object { !$_.Gizli -and !$_.Arac -and $_.Derece -eq 'Kötü' }).Count; $dikkat = @($satirlar | Where-Object { !$_.Gizli -and !$_.Arac -and $_.Derece -eq 'Orta' }).Count; $saat = (Get-Date).Hour
    $selam = if ($saat -lt 5) { 'İyi geceler!' } elseif ($saat -lt 12) { 'Günaydın!' } elseif ($saat -lt 18) { 'İyi günler!' } else { 'İyi akşamlar!' }
    $selam = "$(Cevir $selam) "
    if ($script:onarim) { , @("$selam$(Cevir "Şu an bununla uğraşıyorum: $($script:onarim.Satir.Ad)")", '') }
    elseif ($script:tarama.Count) { , @("$selam$(Cevir "Şu an buna bakıyorum: $($script:tarama[0].Ad)")", '') }
    elseif ($acil) { , @("$selam$(Cevir "$acil acil sorun buldum. Önce onlara bakalım.")", 'Kötü') }
    elseif ($dikkat) { , @("$selam$(Cevir "Acil bir şey yok ama $dikkat konu dikkat istiyor.")", 'Orta') }
    else { , @("$selam$(Cevir 'Bilgisayarın sağlıklı görünüyor.')", '') }
    switch ($script:oynayan) {
        'SSaglik' {
            , @((Cevir 'Tarama hiçbir şeyi değiştirmez, yalnız bakarım. Onarımı sen istemeden başlatmam.'), '')
            $s = [Diagnostics.Stopwatch]::GetTimestamp() / [Diagnostics.Stopwatch]::Frequency; if ($s -ge 172800) { , @((Cevir "Bilgisayarın $([int][Math]::Floor($s / 86400)) gündür açık. Arada bir yeniden başlatmak iyi gelir."), '') } else { , @((Cevir "Bilgisayarın $([int][Math]::Max(1, [Math]::Floor($s / 3600))) saattir açık."), '') }
        }
        'STeshis' {
            , @((Cevir 'Bir şikâyetin mi var? Listeden seç, sebebini birlikte arayalım.'), 'Ne Sorunun Var?')
            , @((Cevir 'Sorun yeni başladıysa son günlerde neyin değiştiğine bakalım.'), 'Ne Değişti?')
        }
        'SBakim' {
            $s = [IO.DriveInfo]$env:SystemDrive; , @((Cevir "$($env:SystemDrive) sürücüsünde $([int]($s.AvailableFreeSpace / 1GB)) GB boş yer var (%$([int]($s.AvailableFreeSpace / $s.TotalSize * 100)))."), 'Disk')
            , @((Cevir 'Programlarının yenisi çıkmış mı, bir bakalım mı?'), 'Güncellemeler')
            , @((Cevir 'Belleği en çok hangi program kullanıyor, merak ediyor musun?'), 'Bellek')
        }
        'SSistem' {
            , @((Cevir 'Bilgisayar yavaş açılıyorsa, açılışta çalışan programlara bakalım.'), 'Başlangıç')
            , @((Cevir 'İstemediğin bir programı internete kapatabilirsin.'), 'Güvenlik Duvarı')
            , @((Cevir 'Bir işlemden pişman olursan yedeği burada bulursun.'), 'Geri Al')
        }
    }
}
$balonSaati = New-Object Windows.Threading.DispatcherTimer; $balonSaati.Interval = [TimeSpan]::FromSeconds(9)
$balonSaati.Add_Tick({ if (!$Balon.Child.IsMouseOver) { BalonKapat } })
function BalonKapat {
    $balonSaati.Stop(); $Balon.IsOpen = $false
    if ($script:selam) { SahneBitir; $script:selam = $false; if ($script:oynayan) { SahneBaslat; Canlandir $SahneYeri $Saydamlik 1 250 .2 } }
}
$SahneYeri.Add_Click({
    if (!$script:oynayan) { return }
    $l = @(Sozler); $s = $l[$script:soz % $l.Count]; $script:soz++
    SahneBitir; $script:selam = $true; SahneBaslat; Canlandir $SahneYeri $Saydamlik 1 200 .3
    $BalonYazi.Text = $s[0]; $script:sozMenusu = $s[1]; $BalonDugme.Visibility = if ($s[1]) { 'Visible' } else { 'Collapsed' }
    $BalonDugme.Content = Cevir $(if ($s[1] -in 'Kötü','Orta') { 'Göster' } else { 'Aç' })
    $Balon.IsOpen = $true; Canlandir $BalonYazi $Saydamlik 1 300 0; $balonSaati.Stop(); $balonSaati.Start()
})
$BalonDugme.Add_Click({ BalonKapat; ($MenuOgeleri | Where-Object Tag -eq $script:sozMenusu | Select-Object -First 1).IsChecked = $true })
# Balon ayri bir penceredir; ana pencere tasininca ya da arkaya gecince havada kalmasin.
$w.Add_Deactivated({ BalonKapat }); $w.Add_LocationChanged({ BalonKapat })
$MenuAlani.Add_SizeChanged({ SahneSec }); $Filtreler.Add_SizeChanged({ SahneSec })
$w.Add_StateChanged({ NabizAk; Hareket })

$saat = New-Object Windows.Threading.DispatcherTimer
$saat.Interval = [TimeSpan]::FromMilliseconds(150)
$saat.Add_Tick({
    if ($KonsolSatiri.Height.IsStar -and !$script:onarim -and !$script:sira.Count) { $KonsolSatiri.Height = '0' }
    if ($script:asama -eq 'aciliyor') {
        $oran = $script:acilis.ElapsedMilliseconds / $AcilisSuresi
        if (!$Animasyon -or $oran -ge 1) { Patlat } else { HalkaDoldur ([int]($oran * 118)); $KAlt.Text = Cevir ($script:tarama[0].Ad) }
    }
    elseif ($script:menuBekliyor) { MenuTara }
    if ($script:tarama.Count) {
        $degisti = $false
        foreach ($t in $script:tarama.ToArray()) {
            $bitti = !(@($t.Isciler | ForEach-Object { $_.Is.IsCompleted }) -contains $false); $m = $null
            while ($t.Kuyruk.TryDequeue([ref]$m)) {
                if ($m.Basla) { $t.Ad = $m.Basla } else { SatirKoy $m.Id $m.Sonuc; [void]$script:taranan.Add($m.Id); $t.Biten += SureAl $m.Id; $degisti = $true }
                $Durum.Text = Cevir "Taranıyor: $($t.Ad) (%$([int]($t.Biten / $t.Toplam * 100)))$(if ('DiskKlasor' -in $t.Idler) { '. Diskler okunuyor; ilk seferde 2 dakika sürebilir, bu arada diğer menülere geçebilirsin.' })"
            }
            if ($bitti) {
                [void]$script:tarama.Remove($t); $degisti = $true
                try { foreach ($i in $t.Isciler) { [void]$i.PS.EndInvoke($i.Is) }; Guncelle; & $t.Sonra } catch { $Durum.Text = Cevir "Tarama yarıda kaldı: $($_.Exception.Message)" }
                foreach ($i in $t.Isciler) { $i.PS.Dispose() }
            }
        }
        if ($degisti) { Guncelle; NabizCiz }
    }
    elseif ($script:onarim) { if ($script:onarim.Surec.HasExited) { OnarimBitti } else { KonsolYerlestir } }
    elseif ($script:sira.Count) { SiradakiniBaslat }
    elseif ($satirlar.Count -and (Get-Date) -ge $script:sonrakiBakis) { HavuzuIzle }
})
$saat.Start()
# Yakalanmayan hata pencereyi kapatmasin. Hata zamanlayicinin icinde olduysa o da durur; yeniden baslatilir.
$w.Dispatcher.Add_UnhandledException({ param($g, $e) $e.Handled = $true; $Durum.Text = Cevir "Beklenmedik bir hata oldu: $($e.Exception.Message)"; $saat.Stop(); $saat.Start() })
# Logolar kullanicinin gorsellerinden; simge iki renkli S.
function ResimYukle([string]$Ad) { $r = New-Object Windows.Media.Imaging.BitmapImage; $r.BeginInit(); $r.CacheOption = 'OnLoad'; $r.UriSource = [Uri](Join-Path $PSScriptRoot $Ad); $r.EndInit(); $r.Freeze(); $r }
$Logo.Source = ResimYukle 'logo.png'; $KLogo.Source = ResimYukle $(if ($AcikMi) { 'logo-ana-acik.png' } else { 'logo-ana.png' }); $w.Icon = ResimYukle 'simge.png'
# Baslik cubugu pencereyle ayni koyu gri olur (Windows 11).
$tur = [AppDomain]::CurrentDomain.DefineDynamicAssembly((New-Object Reflection.AssemblyName 'OSysDwm'), 'Run').DefineDynamicModule('OSysDwm').DefineType('OSysDwm', 'Public, Class')
$tur.DefinePInvokeMethod('DwmSetWindowAttribute', 'dwmapi.dll', 'Public, Static, PinvokeImpl', 'Standard', [int], [Type[]]@([IntPtr], [int], [int].MakeByRefType(), [int]), 'Winapi', 'Auto').SetImplementationFlags('PreserveSig')
# Onarim penceresini programin icine yerlestirmek icin (KonsolYerlestir).
foreach ($f in @('FindWindowExW', [IntPtr], @([IntPtr], [IntPtr], [string], [IntPtr])), @('GetWindowThreadProcessId', [int], @([IntPtr], [int].MakeByRefType())), @('SetParent', [IntPtr], @([IntPtr], [IntPtr])),
    @('GetWindowLongW', [int], @([IntPtr], [int])), @('SetWindowLongW', [int], @([IntPtr], [int], [int])), @('SetFocus', [IntPtr], @(, [IntPtr])), @('PostMessageW', [bool], @([IntPtr], [int], [IntPtr], [IntPtr])),
    @('GetWindowTextW', [int], @([IntPtr], [Text.StringBuilder], [int])), @('SetWindowPos', [bool], @([IntPtr], [IntPtr], [int], [int], [int], [int], [int]))) {
    $tur.DefinePInvokeMethod($f[0], 'user32.dll', 'Public, Static, PinvokeImpl', 'Standard', $f[1], [Type[]]$f[2], 'Winapi', 'Unicode').SetImplementationFlags('PreserveSig')
}
# Gorev cubugunda PowerShell degil OSysDoc simgesi cikar; pencere acilmadan once cagrilmali.
$tur.DefinePInvokeMethod('SetCurrentProcessExplicitAppUserModelID', 'shell32.dll', 'Public, Static, PinvokeImpl', 'Standard', [int], [Type[]]@([string]), 'Winapi', 'Unicode').SetImplementationFlags('PreserveSig')
$tur.DefinePInvokeMethod('SHGetPropertyStoreForWindow', 'shell32.dll', 'Public, Static, PinvokeImpl', 'Standard', [int], [Type[]]@([IntPtr], [Guid].MakeByRefType(), [IntPtr].MakeByRefType()), 'Winapi', 'Unicode').SetImplementationFlags('PreserveSig')
$dwm = $tur.CreateType()
[void]$dwm::SetCurrentProcessExplicitAppUserModelID('OSysDoc.OSysDoc')
# Dugmenin adi da OSysDoc olur; ad yalniz acma komutuyla birlikte gecerlidir. WPF'in ic turleri kullanilir, derleme beklenmez.
function GorevCubuguAdi([IntPtr]$h) {
    $wpf = [Windows.Window].Assembly; $yaz = $wpf.GetType('Standard.IPropertyStore').GetMethod('SetValue')
    $iid = [Guid]'886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99'; $ptr = [IntPtr]::Zero
    if ($dwm::SHGetPropertyStoreForWindow($h, [ref]$iid, [ref]$ptr)) { return }
    $depo = [Runtime.InteropServices.Marshal]::GetObjectForIUnknown($ptr); [void][Runtime.InteropServices.Marshal]::Release($ptr)
    $exe = Join-Path $PSScriptRoot 'OSysDoc.exe'
    $komut = if (Test-Path -LiteralPath $exe) { "`"$exe`"" } else { "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`"" }
    foreach ($o in @(2, $komut), @(3, "$PSScriptRoot\OSysDoc.ico,0"), @(4, 'OSysDoc'), @(5, 'OSysDoc.OSysDoc')) {
        $anahtar = [Activator]::CreateInstance($wpf.GetType('Standard.PKEY'), [Reflection.BindingFlags]'Instance, Public, NonPublic', $null, [object[]]@([Guid]'9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3', [uint32]$o[0]), $null)
        $deger = [Activator]::CreateInstance([Windows.DependencyObject].Assembly.GetType('MS.Internal.Interop.PROPVARIANT'), $true); $deger.GetType().GetMethod('SetValue', [Reflection.BindingFlags]'Instance, Public, NonPublic', $null, [Type[]]@([string]), $null).Invoke($deger, @([string]$o[1]))
        [void]$yaz.Invoke($depo, [object[]]@($anahtar, $deger))
    }
}
function BaslikRengi {
    $h = (New-Object Windows.Interop.WindowInteropHelper $w).Handle
    $v = [int]!$AcikMi; [void]$dwm::DwmSetWindowAttribute($h, 20, [ref]$v, 4); $v = if ($AcikMi) { 0xEEEBE7 } else { 0x282523 }; [void]$dwm::DwmSetWindowAttribute($h, 35, [ref]$v, 4)
}
$w.Add_SourceInitialized({
    BaslikRengi
    try { GorevCubuguAdi (New-Object Windows.Interop.WindowInteropHelper $w).Handle } catch { }   # yalniz gorunus; olmazsa program yine acilir
})
$w.Add_Closing({ param($p, $e) if ($script:onarim -and !(Sor 'Onarım sürüyor' 'Program kapanırsa süren onarım devam eder, sırada bekleyenler çalışmaz.' '' 'Yine de kapat')) { $e.Cancel = $true } else { KonsolBirak } })
# Kucuk ekranda (or. 1920x1080, %150 olcek) pencere calisma alanina sigar; yoksa baslik cubugu ekranin ustunden tasar.
$alan = [Windows.SystemParameters]::WorkArea
$w.MinWidth = [Math]::Min($w.MinWidth, $alan.Width); $w.MinHeight = [Math]::Min($w.MinHeight, $alan.Height)
$w.Width = [Math]::Min($w.Width, $alan.Width); $w.Height = [Math]::Min($w.Height, $alan.Height)
[void]$w.ShowDialog()
$saat.Stop()