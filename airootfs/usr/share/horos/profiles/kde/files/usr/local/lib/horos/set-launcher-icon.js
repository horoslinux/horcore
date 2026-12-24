// Configure the launcher in the running Plasma session.
var count = 0;
var types = ["org.kde.plasma.kickoff", "org.kde.plasma.kicker", "org.kde.plasma.kickerdash"];
var panelList = panels();
for (var p = 0; p < panelList.length; ++p) {
    for (var t = 0; t < types.length; ++t) {
        var widgets = panelList[p].widgets(types[t]);
        for (var w = 0; w < widgets.length; ++w) {
            widgets[w].currentConfigGroup = ["General"];
            widgets[w].writeConfig("icon", "/usr/share/pixmaps/horos.png");
            widgets[w].reloadConfig();
            ++count;
        }
    }
}
if (count > 0) {
    print("HOROS_LAUNCHER_OK");
}
