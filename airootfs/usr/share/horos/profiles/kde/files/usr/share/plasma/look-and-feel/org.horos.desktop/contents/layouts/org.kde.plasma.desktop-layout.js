// Keep Plasma's standard panel and folder view on a fresh desktop.
loadTemplate("org.kde.plasma.desktop.defaultPanel");

var screens = desktops();
for (var i = 0; i < screens.length; ++i) {
    screens[i].wallpaperPlugin = "org.kde.image";
    screens[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    screens[i].writeConfig("Image", "file:///usr/share/wallpapers/horos-wallpaper-02/contents/images/1920x1080.jpg");
}
