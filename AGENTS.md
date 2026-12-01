# 弦外工作区守则

弦外（Overtone）是 MeloX 的衍生版本。同步上游、移植功能或重构共享组件时，以本仓库已经交付的界面和交互为基线。

## 同步上游时必须报告的冲突

1. 用 `git merge-base HEAD <上游引用>` 找共同祖先，分别用 `git diff --find-renames` 对照祖先到当前弦外、祖先到目标上游的改动。查看双方改过的页面，也检查共享组件、导航入口、条件分支与资源。即使 Git 能自动合并，组件换了调用方、某个设置组合改走另一套布局，也可能覆盖本地定制。
2. 发现这种冲突，**在采用上游改动前主动告诉用户**。点明受影响的页面与触发条件、弦外当前的表现、上游会改变什么、相关提交或路径，以及建议如何兼容。已经合入才发现的回归也要报告。只有两种行为确实无法兼容时，才请用户决定取舍。
3. 合并兼容改动时保留弦外的交互，从真实入口验证两边受影响的场景。涉及外观时检查相应主题、尺寸或滚动状态；涉及设置时覆盖开关组合。在交付说明中交代冲突的处理结果和实际验证范围。

## 已交付的 iOS 界面定制

下列路径相对仓库根目录。提交用于找回设计依据；文件移动后沿调用关系核对。以后新增或有意替换弦外定制时，同一次修改中更新相应条目。

| 页面 | 应保留的可见行为 | 实现入口与历史依据 |
| --- | --- | --- |
| 艺人详情 | 艺人主图向同一张图生成的背景渐隐，滚动和主题切换时衔接连续。三个播控按钮为平面圆形，分享和更多使用系统 `primary` 前景色。置顶最新专辑卡片外圆角 30 pt、封面圆角 16 pt，卡片无描边。 | `MeloX/Features/Artist/`、`MeloX/Shared/Media/ImmersiveCollectionArtwork.swift` · `b65e8ea` |
| 播放器与歌词 | 动态封面上下缘与背景融合，从后台或歌词页返回后可恢复。点大封面进入歌词，点歌词页封面回到大封面；无歌词时左下角入口灰显禁用。核对 iPhone 与 iPad 横屏的入口。 | `MeloX/Features/Player/`、`MeloX/Core/Lyrics/` · `b7b5095`、`bbe3175` |
| 专辑、歌单与歌曲行 | 专辑长标题可占两行并增加行高，单行保持紧凑。保留正在播放的波形、适用的滑动操作，以及专辑和歌单分享按钮旁的下载进度。顺序播放整张专辑时保留原曲衔接。 | `MeloX/Features/Album/`、`MeloX/Features/Playlist/`、`MeloX/Shared/Media/`、`MeloX/Core/Playback/` · `d3e151a`、`b7b802f`、`bbe3175` |
| 首页、资料库与外观设置 | 首页右上角头像进入个人页，资料库提供新建歌单入口、“最近在听”和分类浏览，设置支持独立强调色与 App 图标。 | `MeloX/App/ContentView.swift`、`MeloX/Features/Library/`、`MeloX/Features/Settings/Application/` · `d3e151a`、`b525adf`、`49303e1` |
| 搜索 | 发现、历史和输入联想使用标准顶栏；提交后用带分类筛选和滚动边缘效果的结果页，再点搜索标签可聚焦输入框。音源开关影响查询来源，所有配置都应保留弦外结果列表与播放状态的呈现。改动时对照全开和仅网易云两种配置。 | `MeloX/Features/Search/`、`MeloX/Shared/Media/TrackRowView.swift`、`MeloXShared/MusicSources/` · `49303e1`、`b3ddc26` |
| 账号与社交 | 保留游客个人页、短信／扫码／网页登录入口；紧凑收件箱、会话进出时底栏渐隐渐显、点头像或昵称进入个人页，以及评论和提及的切换与通知跳转。 | `MeloX/Features/Account/`、`MeloX/Features/Settings/Account/`、`MeloX/Features/Messages/`、`MeloX/Features/Song/` · `62568e9`、`0d2942f`、`b7b5095` |
| 歌曲评论弹层 | 从歌曲页打开时，第一屏从歌曲头图开始，内容与弹层水平对齐。评论和封面载入后维持阅读位置；从消息点进指定评论时定位到对应楼层。验证首次打开、关闭后重开与通知跳转。 | `MeloX/Features/Song/SongCommentsView.swift`、`MeloX/Features/Messages/InboxActivityView.swift` |
