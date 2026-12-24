// Keep Plasma's standard panel and folder view on a fresh desktop.
loadTemplate("org.kde.plasma.desktop.defaultPanel");

var screens = desktops();
for (var i = 0; i < screens.length; ++i) {
    screens[i].wallpaperPlugin = "org.kde.image";
    screens[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    screens[i].writeConfig("Image", "file:///usr/share/wallpapers/horos-wallpaper-02/contents/images/1920x1080.jpg");
}

// Configure the launcher created by the default panel template.
var panelList = panels();
for (var p = 0; p < panelList.length; ++p) {
    var launchers = panelList[p].widgets("org.kde.plasma.kickoff");
    for (var j = 0; j < launchers.length; ++j) {
        var launcher = launchers[j];
        launcher.currentConfigGroup = ["General"];
        launcher.writeConfig("icon", "horos");
        launcher.writeConfig("customButtonImage", "file:///usr/share/pixmaps/horos.png");
        launcher.writeConfig("useCustomButtonImage", true);
    }
}
