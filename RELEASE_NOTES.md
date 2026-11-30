# Overtone Release Notes / 弦外更新日志

## iOS + Apple Watch

### 简体中文

- 歌曲可在后台下载，歌单和专辑的分享按钮旁会显示下载进度圆环。优化了歌曲列表滚动、播放预加载和页面缓存。

- 「我的消息」采用更紧凑的会话列表。聊天时底栏渐隐，返回时渐显，点按顶部头像或昵称可查看对方主页。
- 「评论和 @提及」可在标题栏下方随时切换。点开评论或点赞通知可直接查看对应评论，歌曲评论区会补全歌名、歌手和封面。
- 播放页支持全屏动态封面，顶部和底部延续封面色彩。从歌词页切回或回到前台时，封面可继续播放。
- 游客可直接打开个人页，并选择短信、二维码或网页登录。
- 音乐库新增「最近在听」，优化播放列表、艺人、云盘和下载页，并缓存歌曲、专辑与艺人列表的排序结果。
- 歌曲行支持滑动排入下一首、下载及移除。播放时封面显示五条实时波形，暂停时保留暗色封面和收平的波形。
- 在「设置 → 通用」可分别切换强调色和 App 图标。歌词翻译可直接开关，系统播放控件也可收藏歌曲。
- 增加了「本地音乐」，可批量导入音频离线播放，也可扫描文件夹及其子目录，在原位置播放歌曲。再次扫描可更新曲库，支持按歌名、歌手或专辑搜索
- 增加了本地歌词，可读取音频内嵌歌词或手动指定歌词文件，扫描的歌曲还会自动匹配同目录的同名歌词。LRC 随播放逐行高亮，TTML 支持逐词同步，TXT 可滚动阅读
- 增加了自定义歌词源，支持通过 HTTPS 地址模板获取 LRC、TTML 或 JSON 歌词，并在歌词设置中切换来源
- 增加了音乐源插件，可在通用设置中导入、配置和启用 .meisource 插件，可选择默认源。歌曲搜索无结果或请求失败时会自动换源，播放失败时仅尝试能核对为同一录音的来源
- 增加了歌单手动排序，可拖动调整音乐库中的歌单或自建歌单中的歌曲顺序，保存后同步到网易云音乐
- 增加了 overtone:// 跳转链接，可直接打开歌曲、歌单、专辑或歌手详情，例如 overtone://song/186016
- 增加了「一起听」的本机随机播放、单曲循环和列表循环选项（感谢 @Ranco7）
- 增加了「混合播放」设置，开启后可同时听到音乐和其他 App 的声音（感谢 @Ranco7）
- 再次点按「搜索」标签可返回搜索框并输入关键词。
- 首页右上角保留个人头像，资料库右上角可新建播放列表。提交搜索后，结果列表可滚动到顶栏下方。搜索发现、历史记录和输入建议沿用标准顶栏。
- 修复播放页系统音量条上若隐若现的第二个滑块。
- 修改了制作团队与歌手详情页的 UI，使其更贴合 Apple Music
- 修复了快速拖动播放进度条时反复缓冲、播放卡顿的问题
- 修复了深色播放器中歌词分享按钮的文字和图标不可见的问题
- 修复了「一起听」切歌后进度跳回、本机播放操作偶尔未同步，以及更新歌单时重复执行旧播放指令的问题（感谢 @Ranco7）
- 修复了播放地址暂时获取失败时立即提示歌曲不可播放的问题，现在会先自动重试（感谢 @Ranco7）

### English

- Download songs in the background and follow progress in the ring beside Share on playlists and albums. This update also improves track list scrolling, playback preloading and page caching.

- Browse conversations in a denser inbox. The tab bar fades out when you open a chat and back in when you leave. Tap the avatar or name to view the sender’s profile.
- Switch between comments and mentions below the title bar. Open a comment or like notification to jump to the relevant comment, with the song title, artist and artwork loaded in the sheet.
- View full-screen animated artwork with colors that extend above and below the cover. Animation resumes when you return from lyrics or bring the app back to the foreground.
- Open the profile as a guest and choose SMS, QR code or web sign-in.
- Open recently played albums and playlists from the library. Updated playlists, artists, cloud music and downloads, with cached sorting for songs, albums and artists.
- Swipe song rows to play next, download or remove. Five live audio bands appear over the current artwork and settle flat when paused.
- Choose the accent color and app icon separately in General settings. Toggle lyric translation directly and favorite songs from the system playback controls.
- Added Local Music. Import audio files for offline playback or scan a folder and its subfolders to play tracks in place. Rescan to update the library, or search it by title, artist, or album
- Added local lyrics. Scanned tracks can use a matching lyrics file, and any local track can use embedded lyrics or a file you choose. LRC highlights by line, TTML supports word timing, and plain-text lyrics can be scrolled
- Added custom lyrics sources that fetch LRC, TTML, or JSON lyrics using HTTPS URL templates. Switch sources in Lyrics settings
- Added music source plugins. Import, configure, and enable .meisource files in General settings, and choose a default. Song searches try another enabled source on an error or empty result. Playback can recover through a source with a verified recording match
- Added manual ordering for library playlists and tracks in playlists you created. Drag to reorder, then save to sync with NetEase Cloud Music
- Added overtone:// links to open songs, playlists, albums, and artists directly, such as overtone://song/186016
- Added local shuffle, repeat-one, and repeat-all options to Listen Together (thanks to @Ranco7)
- Added a Mix playback setting to play music alongside audio from other apps (thanks to @Ranco7)
- Added a shortcut to start typing by tapping the Search tab again
- Updated the song credits and artist pages to more closely match the design of Apple Music
- Fixed repeated buffering and playback stutter when scrubbing quickly
- Open your profile from Home or create a playlist from the Library toolbar. Submitted search results scroll beneath the navigation bar. Search discovery, recent searches, and suggestions use the standard toolbar.
- Fixed a faint second thumb on the system volume slider in Now Playing.
- Fixed the missing label and icon on the lyrics share button in the dark player
- Fixed Listen Together jumping back after a track change, occasionally missing local playback commands, and replaying old commands after playlist updates (thanks to @Ranco7)
- Fixed songs being reported as unavailable after a temporary playback URL failure. The player now retries first (thanks to @Ranco7)

## macOS

### 简体中文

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
