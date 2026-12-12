# Overtone Release Notes / 弦外更新日志

## iOS + Apple Watch

### 简体中文

- iPad 侧栏可打开独立搜索页；拖动播放进度时切换布局会取消本次拖动，歌词栏为高亮和间奏动画留出空间。
- iOS 支持 AirPlay 歌词延迟补偿。Apple Music 歌词可在外观设置中选用 MelismaKit。
- QQ 主搜索不可用时会尝试同源歌曲建议，音源配置可从通用设置打开。
- 在「设置 → 开发者选项」新增听歌时长同步诊断，可在正常听歌后对照本机上报和网易云听歌足迹的变化。
- 设置搜索回到系统底部工具栏，可在滚动列表时搜索具体选项。
- 关于页更新了标语、维护者和上游作者署名，并提供弦外官网入口。

### English

- Open Search from the iPad sidebar. Resizing cancels an active seek and the lyrics panel leaves room for highlights and interludes.
- iOS compensates for AirPlay lyric latency. Choose MelismaKit in Apple Music lyrics appearance settings.
- QQ song suggestions can recover unavailable search results. Open source configuration from General settings.
- Open Listening Time Sync Diagnostics in Developer Options to compare playback submissions with changes in your NetEase listening footprint.
- Search nested settings from the system bottom toolbar while browsing the list.
- About now features a new tagline, maintainer and upstream author credits, and the Overtone website.

## macOS

### 简体中文

- 从艺人页查看、搜索完整歌曲和专辑目录，点歌手或专辑署名可打开对应页面。
- 支持 AirPods 系统空间音频；Apple Music 歌词可选用 MelismaKit。菜单栏歌词按屏幕记住位置，并只显示主唱。
- QQ 主搜索不可用时会尝试同源歌曲建议。
- 增加了音乐库侧栏的「本地音乐」，可批量导入音频离线播放，也可扫描文件夹及其子目录，在原位置播放歌曲。再次扫描可更新曲库
- 增加了本地歌词，可读取音频内嵌歌词或手动指定歌词文件，扫描的歌曲还会自动匹配同目录的同名歌词。LRC 随播放逐行高亮，TTML 支持逐词同步，TXT 可滚动阅读
- 增加了自定义歌词源，支持通过 HTTPS 地址模板获取 LRC、TTML 或 JSON 歌词，并在歌词设置中切换来源
- 增加了音乐源插件，可在通用设置中导入、配置和启用 .meisource 插件，可选择默认源。歌曲搜索无结果或请求失败时会自动换源，播放失败时仅尝试能核对为同一录音的来源
- 增加了歌单手动排序，可拖动调整音乐库中的歌单或自建歌单中的歌曲顺序，保存后同步到网易云音乐
- 增加了 overtone:// 跳转链接，可直接打开歌曲、歌单、专辑或歌手详情，例如 overtone://song/186016
- 增加了收藏歌曲搜索，支持按歌名、歌手或专辑查找，并播放全部匹配歌曲（感谢 @BAOXIAOPAI）
- 增加了歌单内每首歌曲的封面（感谢 @hellomyonly55）
- 增加了悬浮歌词的位置锁定、鼠标穿透和播放控制，重新打开时会恢复窗口位置和大小（感谢 @hellomyonly55）
- 修复了快速拖动播放进度条时反复缓冲、播放卡顿的问题
- 修复了搜索页顶部搜索框与听歌识曲按钮的背景连在一起的问题
- 修复了从歌单内点播歌曲时只将已加载歌曲加入队列的问题（感谢 @hellomyonly55）
- 修复了进入歌单详情页后底部播放条被遮挡的问题（感谢 @hellomyonly55）
- 修复了 AutoMix 切歌后歌名、封面和歌词仍停留在上一首的问题（感谢 @hellomyonly55）
- 修复了播放设置窗口较窄时说明文字横向溢出的问题（感谢 @hellomyonly55）

### English

- Browse and search complete artist catalogs and open artists and albums from their credits.
- Use system spatial audio with AirPods or select MelismaKit for lyrics. Menu bar lyrics remember each display’s placement and show the lead vocal.
- QQ song suggestions can recover unavailable search results.
- Added Local Music to the library sidebar. Import audio files for offline playback or scan a folder and its subfolders to play tracks in place. Rescan to update the library
- Added local lyrics. Scanned tracks can use a matching lyrics file, and any local track can use embedded lyrics or a file you choose. LRC highlights by line, TTML supports word timing, and plain-text lyrics can be scrolled
- Added custom lyrics sources that fetch LRC, TTML, or JSON lyrics using HTTPS URL templates. Switch sources in Lyrics settings
- Added music source plugins. Import, configure, and enable .meisource files in General settings, and choose a default. Song searches try another enabled source on an error or empty result. Playback can recover through a source with a verified recording match
- Added manual ordering for library playlists and tracks in playlists you created. Drag to reorder, then save to sync with NetEase Cloud Music
- Added overtone:// links to open songs, playlists, albums, and artists directly, such as overtone://song/186016
- Added search across Liked Songs by title, artist, or album, with an option to play all matches (thanks to @BAOXIAOPAI)
- Added artwork for individual tracks in playlists (thanks to @hellomyonly55)
- Added position locking, click-through, and playback controls to Floating Lyrics. Reopening the window restores its position and size (thanks to @hellomyonly55)
- Fixed repeated buffering and playback stutter when scrubbing quickly
- Fixed the search field and music recognition button sharing a stretched toolbar background on the Search page
- Fixed playlist playback queuing only the tracks already loaded (thanks to @hellomyonly55)
- Fixed the bottom playback bar being obscured on playlist detail pages (thanks to @hellomyonly55)
- Fixed the title, artwork, and lyrics staying on the previous track after an AutoMix transition (thanks to @hellomyonly55)
- Fixed text overflowing horizontally in narrow Playback settings windows (thanks to @hellomyonly55)
