# Seaward

[English](#english) | [中文](#中文)

## English

A short 3D game about a green sea turtle hatchling's first night: digging out of the nest and crawling across the beach to the sea, past artificial lights, ghost crabs, seabirds, footprints and litter. You are not one turtle but one of about 100 hatchlings leaving nests along the beach tonight. When yours is lost, you carry on as another. At the end you see how many reached the water, and why the others didn't.

Roughly one hatchling in a thousand survives to adulthood. The game is meant for all ages, for schools and conservation events, and every danger in it is a real one.

**Play it in your browser:** https://qixiangfan.github.io/Seaward/ (on a computer, with a keyboard or a gamepad; about 19 MB to download).

**Status:** nearly ready for release. Stage 6 is playable: 100 hatchlings from ten nests crawl for the sea on a moonlit beach. The lights of a hotel and promenade behind the dunes draw many of them the wrong way. Ghost crabs wait at their burrows, holes, tyre ruts and fishing line trap the unlucky, and when dawn comes the gulls arrive and the sand heats up. Each way of being lost ends with a short fact card. Reaching the water is not the end: the hatchlings have to dive under the breaking waves and swim out past them, while fish hunt just beyond. The night ends with its numbers, a hatchling swimming off into open water, and four things anyone can do to help. The beach can be heard as well as seen: crickets and wind in the dunes, traffic beyond the hotel, waves breaking in time with the ones on screen, gulls, crabs and splashes where they happen, everything muffled under the water, and music over the title and the deep sea.

People come down to the beach to watch, too. Their torches and phone lights pull hatchlings toward them, in among their feet, where in the dark nobody sees a hatchling underfoot. After a night, you can **protect this beach**: choose what the people here do differently (switch off the lights, leave the beach flat, take the litter home, watch from a distance with lights off), then play the same beach and the same hatchlings again and compare how many reach the sea. The crabs, gulls and fish are still there; what changes is what people do. There are three difficulty levels, which change only your own hatchling and how long the night lasts, and settings for volume, language and full screen.

### Running it

1. Install [Godot 4](https://godotengine.org/download) (4.7 or newer, standard version, not .NET).
2. Open Godot, choose **Import**, and select `project.godot` in this folder.
3. Press **F5** (or the ▶ button) to play.

The project uses the Compatibility renderer so the same build runs in web browsers.

**Controls:** W or ↑ to crawl, A/D or ←/→ to turn, Shift to sprint (in the water: dive), Esc to pause. A gamepad works too (left stick, right trigger to sprint or dive).

### For developers

- `tools/synth_audio.gd` generates the synthesised sounds in `audio/` (the chimes, the click, the sand scrape and so on): `godot --headless --path . -s tools/synth_audio.gd`
- `tools/prepare_sounds.py` cuts, loops and encodes the recorded sounds and the music from the original downloads listed in [CREDITS.md](CREDITS.md): put them in one folder and run `python3 tools/prepare_sounds.py <folder>` (needs Python with `numpy` and `soundfile`).
- `tools/subset_font.py` rebuilds the font subsets in `fonts/` after the text in `i18n/strings.csv` changes (needs Python with `fonttools`).
- `tests/test_world.gd` checks the terrain, sea, surf, obstacle and hazard maths, and runs whole clutches: `godot --headless --path . -s tests/test_world.gd`
- A whole run with the autopilot, printing a JSON report: `godot --headless --path . --fixed-fps 60 -- --autopilot --skip-title --report --quit-on-finish` (add `--lights=off` to compare)
- `tools/sim_clutch.gd` runs a whole night's hatchlings without graphics and prints how many reach the sea with the lights on and off, and what the rest were lost to; the light brightness and the hazards were tuned with it: `godot --headless --path . -s tools/sim_clutch.gd` (add `-- --protect` for the protector's night)
- `tools/publish_web.sh` exports the web version and publishes it on GitHub Pages (the `gh-pages` branch): `tools/publish_web.sh <path to godot>`
- `scripts/dev/dev_tools.gd` lists the other command-line options (screenshots, start position, jumping to the ending, language, `--difficulty=easy|normal|hard`, `--protect` and so on).
- Settings, and the first night remembered for protector mode, are saved in `user://settings.cfg` (in a browser, its local storage).
- The facts the game states, with their sources, are in [docs/facts.md](docs/facts.md).

### License

The code is released under the [MIT License](LICENSE). Third-party assets keep their own licenses, listed in [CREDITS.md](CREDITS.md).

## 中文

一款关于绿海龟幼龟出生第一夜的 3D 小游戏：从沙下的巢穴挖出来，穿过沙滩爬向大海，一路上要躲过人造灯光、鬼蟹、海鸟、脚印坑和垃圾。你控制的不是一只海龟，而是今晚从沙滩上各个巢穴里爬出来的大约 100 只小海龟中的一只。你那只没能活下来时，你会接着控制另一只。结局会告诉你有几只到达了大海，其余的为什么没有。

现实中，大约一千只幼龟里只有一只能活到成年。这款游戏面向全年龄，适合学校和海洋保护活动使用，游戏里的每一种危险都是真实存在的。

**在浏览器里直接玩：** https://qixiangfan.github.io/Seaward/ （请用电脑，配键盘或手柄；需要下载约 19 MB）。游戏默认是英文，可以在“Settings”里切换成中文。

**进度：** 接近发布。阶段 6 已经可以玩：月光下，10 个巢穴里的 100 只小海龟一起爬向大海。沙丘后面酒店和步道的灯光会把其中很多只引向错误的方向；鬼蟹守在洞口，沙坑、车辙和渔线会困住运气不好的小海龟；天快亮时海鸥飞来，沙子也越来越烫。每一种死因都会弹出一张简短的知识卡片。到了水边还没结束：小海龟要在浪头打下来时潜到浪底下，游过碎浪区，而碎浪外面还有鱼在捕猎。一夜结束时，会看到这一晚的数字、一只小海龟游向深海的画面，以及人人都能做的 4 件事。沙滩上也有声音：沙丘里的蟋蟀和风声，酒店后面的车流声，和画面同步拍岸的海浪，海鸥、鬼蟹和水花都在它们所在的位置响起；潜到水下时一切都变闷；标题画面和深海结局配有音乐。

也会有人来沙滩上看小海龟。他们的手电筒和手机灯光会把小海龟引到他们脚边，而在黑暗中，没人看得见脚下的小海龟。玩过一晚之后，可以选择**保护这片沙滩**：选一选这里的人们这一次怎么做（关掉海边的灯、填平沙坑、带走垃圾、远远地看并关掉灯光），然后在同一片沙滩上、和同一窝小海龟再过一晚，比一比有多少只到达大海。鬼蟹、海鸥和鱼都还在；能改变的，是人的做法。难度有简单、普通、困难三档，只改变你自己的小海龟和夜晚的长短；设置里可以调音量、语言和全屏。

### 如何运行

1. 安装 [Godot 4](https://godotengine.org/download)（4.7 或更新，标准版，不是 .NET 版）。
2. 打开 Godot，点 **导入（Import）**，选择本文件夹里的 `project.godot`。
3. 按 **F5**（或 ▶ 按钮）开始游戏。

项目使用 Compatibility 渲染器，因此同一份项目可以直接导出网页版。

**操作：** W 或 ↑ 爬行，A/D 或 ←/→ 转向，Shift 冲刺（在水里是潜水），Esc 暂停。也支持手柄（左摇杆移动，右扳机冲刺或潜水）。

### 开发者说明

- `tools/synth_audio.gd` 生成 `audio/` 里用代码合成的音效（提示音、按钮声、爬沙声等）：`godot --headless --path . -s tools/synth_audio.gd`
- `tools/prepare_sounds.py` 把 [CREDITS.md](CREDITS.md) 里列出的录音和音乐原始文件剪切、做成循环并编码：把下载的文件放进同一个文件夹，运行 `python3 tools/prepare_sounds.py <文件夹>`（需要装了 `numpy` 和 `soundfile` 的 Python）。
- `i18n/strings.csv` 里的文字改动后，用 `tools/subset_font.py` 重新生成 `fonts/` 里的字体子集（需要装了 `fonttools` 的 Python）。
- `tests/test_world.gd` 检查地形、海浪、碎浪区、障碍物和各种危险的计算，并跑几窝完整的小海龟：`godot --headless --path . -s tests/test_world.gd`
- 让自动驾驶完整跑一遍，并输出 JSON 报告：`godot --headless --path . --fixed-fps 60 -- --autopilot --skip-title --report --quit-on-finish`（加上 `--lights=off` 可以对比关灯的情况）
- `tools/sim_clutch.gd` 不开画面跑完一整夜的小海龟，统计开灯和关灯时各有多少只到达大海、其余的死于什么原因；灯光亮度和各种危险的强度都是用它调出来的：`godot --headless --path . -s tools/sim_clutch.gd`（加上 `-- --protect` 跑保护之后的那一晚）
- `tools/publish_web.sh` 导出网页版并发布到 GitHub Pages（`gh-pages` 分支）：`tools/publish_web.sh <godot 路径>`
- 其他命令行选项（截图、起点位置、直接跳到结局、切换语言、`--difficulty=easy|normal|hard`、`--protect` 等）列在 `scripts/dev/dev_tools.gd` 的开头。
- 设置和保护者模式要对比的“第一晚”保存在 `user://settings.cfg`（网页版保存在浏览器的本地存储里）。
- 游戏里讲到的知识和出处列在 [docs/facts.md](docs/facts.md)。

### 许可证

代码采用 [MIT 许可证](LICENSE) 开源。第三方素材沿用各自的许可证，列在 [CREDITS.md](CREDITS.md) 里。
