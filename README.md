# dsh-session-delete

给 DeepSeek Harness WebUI 的会话右键菜单补一个「删除会话」。

DSH 用得越久，侧边栏攒的会话越多。官方到 0.2.2-rc.5、甚至 0.3.0 都只给归档不给删，等不到就自己做了一个，发出来给有同样困扰的人。你在别的版本或平台上试过、或者有更好的做法，欢迎 issue 和 PR。

这个补丁没有冒犯官方的意思。DSH 本身做得挺好，删除会话更像是优先级和实现成本的问题——官方没有卸载驻留会话实体的 API，要做干净并不容易。哪天官方自己出了这功能，这个补丁就退役。

## 先说清楚

- 实测环境：dsh web `0.2.2-rc.5`，macOS。其他 0.2.x 大概率也能打；打不上时 `apply.sh` 会直接报错退出，不会打一半留烂摊子。
- 桌面版没测过。补丁全是 JS 文件，本身不挑平台，主要差别在重启命令（脚本里写的是 macOS 的 `launchctl`）。
- 非官方补丁，直接改 dsh 安装目录下的文件。升级 dsh 会把补丁覆盖掉，升级后重跑一次 `apply.sh` 就行。
- 删除是真删，没有回收站。想清楚再点。

## 怎么用

clone 或者下 Release 里的 zip，然后：

```bash
bash apply.sh
launchctl kickstart -k gui/501/com.deepseek.harness   # macOS 重启生效
```

`apply.sh` 默认用 `npm root -g` 找 dsh 的安装位置，找不到就手动传：

```bash
bash apply.sh <你的 @deepseek-ai 包目录>
```

也可以把整个目录丢给自己的 agent，说一句「按 README 打这个补丁」，下面的操作手册就是写给 agent 看的，每步都带验证条件。

装完后侧边栏任意会话右键，就能看到红色的「删除会话」。

## 不想要了

`orig/` 里是打补丁前的官方文件原样备份：

```bash
bash restore.sh
launchctl kickstart -k gui/501/com.deepseek.harness
```

直接拷回，字节级还原成官方原样，不依赖补丁逆向。

## 功能细节

- 删的是：会话目录、工作区账目、置顶标记、projcache；审计日志写在 `~/.dsh/storages/session-delete/audit.jsonl`
- 删正在看的会话：先自动切到邻近会话（下一段优先，没有再上一段，删空了开新会话），然后再删
- 会话还在跑也能删：先归档封印把活儿停了再删文件
- 删除失败（比如权限不够）：自动回滚成只归档，文件原样保留
- 已归档的会话在「只看已归档」筛选里右键一样可以删

## 已知的几个边界

- 活会话删掉后，id 会在归档集合里留个标记到下次重启。这是故意的——驻留内存的实体要靠它挡住写盘。死标记不影响列表显示
- 开了多个标签页时，另一页正看着相关视图可能留一个输入框禁用的死壳，刷新就好（官方 removed 事件的固有行为，不是补丁引入的）
- 「只看已归档」筛选是官方自带的功能，补丁只是借用
- 置顶会话的删除顺序按列表内部 id 序取邻近，和视觉顺序可能有出入，低危，知道就好

## 目录里都是什么

```
orig/        打补丁前的官方文件备份
patches/     unified diff（patch -p1 用）
apply.sh     打补丁：幂等跳过已打文件，打完自检
restore.sh   还原
regen.sh     按 orig/ 重新生成 patches（维护用）
README.md    本文件
```

---

## 操作手册（给人看也行，主要是给 agent 看的）

按顺序来，每步都有判断标准，过不去就停，别硬来。

### 1. 找到安装根目录

找 `dsh-api-session-controller` 包所在的 `@deepseek-ai/` scope 目录：

```bash
npm root -g   # 输出拼上 /deepseek-ai/dsh/node_modules/@deepseek-ai
```

记作 `$ROOT`。判断标准：`ls $ROOT/dsh-api-session-controller/lib/index.js` 存在。

### 2. 核对版本

```bash
node -p "require('$ROOT/dsh-api-session-controller/package.json').version"
```

输出 `0.2.2-rc.5` 就继续。其他版本 `apply.sh` 也可以试（补丁失配会自动拒绝），但不要手动强改文件。

### 3. 打补丁

```bash
bash apply.sh "$ROOT"
```

每个目标文件先查 marker，打过的跳过，没打就 `patch -p1 --forward`；任何一步失败即停，结束自动跑校验。

### 4. 重启

```bash
launchctl kickstart -k gui/501/com.deepseek.harness   # macOS
# 其他平台：按你平时重启 dsh web 的方式重启
```

### 5. 验证

右键一个测试会话 → 红色「删除会话」→ 确认弹窗 → 删除后检查：

- 列表行立即消失
- `~/.dsh/sessions/*/session-<id>/` 目录没了
- `~/.dsh/storages/session-delete/audit.jsonl` 多一行（id/title/size/dir/time）
- `workspace.json` 里该 id 无残留（冷会话）

### 6. 还原

```bash
bash restore.sh "$ROOT"
launchctl kickstart -k gui/501/com.deepseek.harness
```

## 删除的完整顺序（实现说明）

```
1. archiveSession(id, {stopActivity:true})
     持久化归档 + 停掉 turn/jobs/定时任务/子代理 + 激活归档门封印
2. 等 agent 停下来（最多 5 秒 + 500ms 余量）
3. 删会话目录 + projcache
     失败 → unarchive 回滚 + 报 session/delete-failed（会话退化为仅归档）
4. 确认目录真没了
5. detachSession 清工作区账目（逐工作区容错）
   驻留实体还活着就保留归档封印到重启，冷会话全清
   顺手 unpin
6. emit api-session/removed，客户端摘行
7. 写审计日志（失败也写，带 error 字段）
```

补丁具体改了哪几个文件，看 `patches/` 目录名就明白：host 端是
`dsh-api-session-controller`（删除序列 + Remote 描述符）和
`dsh-api-remotes`（客户端方法表），前端是 `dsh-client-ui-workspace`
（菜单、弹窗、toast、八个语言的文案）。
