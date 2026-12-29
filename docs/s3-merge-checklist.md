# Zealot S3 分叉功能与合并复检清单

每次合入官方版本时复制本页到合并记录。逐项写明通过、失败或未测及原因，附测试输出或复现路径。只有验证了入口、操作结果和权限边界才能勾选。页面返回 200 只能说明请求成功。

| 记录项 | 本次填写 |
| --- | --- |
| 上次生产提交、上游基线 | |
| 目标上游标签、提交和基础镜像摘要 | |
| 合并提交、候选镜像 ID、前端资源摘要 | |
| 数据库版本、迁移差异、备份位置及恢复验证 | |
| 测试结果、跳过项、已知风险、回退点 | |
| 上线时间、验证人、线上复测证据 | |

## 1. 合并前后对照

- [ ] 按[同仓扩展说明](../extensions/zealot_s3/README.md)导出组装目录。复核同名文件、策略和任务摘要、7 组补丁及官方改动的交集。在组装目录核对视图与控制器。缺补丁、接入点改变或替换摘要不符时应阻止构建。运行 `bundle exec rails zeitwerk:check`。

- [ ] 分别比较上次上游与旧分叉、新上游与合并结果。首次参考为官方 6.2.2 的 `4e60b2335`、旧 S3 的 `fffe3d628` 和官方 7.1.0 的 `1e92b6387`。以后用实际部署的提交更新这些值。
- [ ] 给旧分叉改动的每个文件标注保留、迁移至新路径、被官方实现替代或待恢复。关注合并后与纯官方完全相同的文件。核对路由、策略、菜单、模板、翻译、Stimulus 注册、队列、定时任务和镜像 COPY。
- [ ] 比较全部 schema_migrations 记录。自定义迁移的时间戳可能大于新增官方迁移，不能只看最大版本。对生产副本演练升级，禁用对外通知和清理。记录分组授权、直接授权、存储、版本对象引用、链接与访问模式的前后差异，不输出凭据。
- [ ] 使用开发机的隔离数据库、MinIO 和测试凭据。不要在共享生产主机并行跑大包演练。只在测试库执行写入、删除、过期、故障和恢复测试。

## 2. 页面、分组与权限

- [ ] 管理员从工作区和管理后台都能打开「应用分组与授权」「对象存储（S3 / OSS）」。顶部无 Donate，首页和应用页侧栏展开、折叠时均无「默认组织」选择器、「新建组织」或「组织成员」入口，账号、主题、平台用户和分组授权仍可用。对照 `app/views/layouts` 和 `app/views/shared/sidebar`。
- [ ] 用管理员检查首页、应用列表、应用详情、管理后台、设置、分组和存储页。检查桌面和移动菜单、空状态、操作按钮和弹窗中是否出现仅用于购买 Pro 的入口。搜索 `organizations.upsell`、`pro_upgrade_url`、`pro_pricing_url`、`Zealot::Pro` 和新增翻译，逐项区分实际可用功能与推广。保留社区版可用功能、授权校验与内部组织上下文。
- [ ] 已登录访问旧地址 `/organizations/new` 应跳至 `/groups`。旧组织表单不能创建分组、变更成员或显示购买弹窗。验证分组管理、应用授权、OSS 存储仍可用。见 `test/s3/unified_install_links.rb` 的导航和旧地址测试。
- [ ] 在应用列表搜索无结果后仍能改关键词。归档、排序和筛选状态保持。分组卡片有成员授权和存储设置。创建应用可选有权管理的分组，普通用户不能指定无权分组。
- [ ] 在分组添加查看者、开发者和管理员，分别验证浏览下载、上传和管理。切换继承并撤销成员，应用直接授权独立保留。列表、仪表盘、归档、调试文件、解析及 API 的可见范围一致。
- [ ] 原全局开发者不能自动获得所有应用权限。线上设置 `ZEALOT_LEGACY_DEVELOPER_BACKFILL=false`，启动升级和手动存储导入都应遵守。先预览 `rails zealot:storage:bootstrap`，核对旧对象键保持不变和重复执行结果。
- [ ] 验证密码及已配置的 OIDC 登录、个人访问令牌读写范围、撤权后旧令牌失效。服务账号仅能操作授权应用，不能网页登录或管理存储。管理 API 不回传密钥，日志和开发错误参数脱敏。参见[管理接口](management-api.md)及[服务账号](service-accounts.md)。
- [ ] 桌面与窄屏核对主题切换、按用户记忆、深色图标、侧栏开合、键盘跳至正文、当前菜单标记和图标按钮名称。渠道顶部显示应用、环境、平台和上传入口，分页可后退，Webhook 可折叠。参见[界面验收记录](ui-upgrade.md)。

- [ ] 版本详情、UDID、统一安装首页和平台详情使用同一前端二维码组件。按 `test/s3/browser/qrcode.cjs` 测浅色、深色、自动跟随系统及与系统相反的手动选择。切换不刷新，不请求二维码图片。解码 16 张截图核对目标，保留四模块留白及旧 SVG、PNG 接口权限。禁用 JS 时检查备用图片。

## 3. 存储、直传与解析

- [ ] 管理员可新增、编辑、检查连接、停用 S3、OSS、R2 和 MinIO。凭据加密保存，轮换不改旧对象位置，已引用配置不能直接删除。按授权限制分组和应用可选存储。优先级为应用、分组、系统默认。
- [ ] 存储管理在 320、375、430 像素宽度及展开侧栏的平板上显示卡片，长名称和 Bucket 可换行，三个操作按钮不重叠。宽屏显示表格。检查新建和编辑单列布局、分组与应用的复选授权、取消全部授权和密钥留空保留。自动化用例见 `test/s3/management_ui.rb`。
- [ ] 新上传绑定生效存储。切换默认桶及并发上传后，旧包、图标和调试文件仍指向原桶。私有桶签名、公开域名、路径样式、前缀和跨域直传分开验证。保留本地文件模式和旧上传 API。参见[存储配置](s3-storage.md)。
- [ ] 浏览器和 [Fastlane 客户端](../clients/fastlane) 分片直传，断网续传、取消、校验失败、失败重试、重复完成和幂等键复用均可复现。同一幂等请求不重复发布。独立发布请求按渠道版本规则检查。
- [ ] 渠道概览 /:slug/overview 在 320、375、390、430、768 和 1280 像素下页面无横向滚动。下载文件名规则在窄屏直接显示说明，桌面悬停可见。直传测试后执行 test/s3/browser/mobile_overflow.cjs，复测首页统计、应用列表与控制台、渠道概览、版本列表与详情、主题、上传和后台设置。使用长应用名和分组名检查顶部导航、授权成员的邮箱和操作按钮、上传渠道和已选文件名。
- [ ] 分片合并后核对实际步骤和「可以关闭窗口」提示。排队、下载、校验、解包、检查 IPA、解析、发布、完成按包类型展示。失败标明阶段。关闭页面后后台完成，重开能看到结果。APK、IPA 验证版本、元数据、图标和 SHA-256。复用已有解析结果，失败清理临时文件，不重复上传。
- [ ] 在没有 Mac、共享队列或宿主机验签服务的 Linux 容器中复测直传与旧 API。拒绝带 ._ 等元数据、解压大小或 CRC 异常、缺少签名资源清单的 IPA。正常 IPA 能发布，Android 和调试文件跳过此检查。容器不验证数字签名，重新打包后 CRC 可重新生成。
- [ ] 可选的 macOS 打包步骤在导出最终 IPA 后运行 python3 clients/verify_ipa.py /path/to/app.ipa，返回非零时停止上传。复测改动已签名资源后 codesign 失败。通过不保证设备授权。此脚本仅用于本地构建产物，Zealot 运行不依赖它。升级 rubyzip 时复测 UX 字段仅有时间戳和完整字段两种包。
- [ ] 校验后台解析的并发、超时、CPU、内存、临时空间和解压限制。任务中断可恢复，旧尝试不能覆盖新结果。撤权后不能继续发布。参见[解析进程](parser-workers.md)。
- [ ] ProGuard 和 dSYM 可上传、解析、下载，校验和查找限定在本应用。无可上传应用、仅查看及归档状态不显示上传按钮。完成链接应进入对应应用。

## 4. 独立链接与下载

- [ ] 应用首页和环境卡片显示统一安装地址、访问模式、设置按钮。编辑别名、固定短链接、默认 Android 和 iOS 渠道后无需刷新即可核对结果。旧别名可用，重名、大小写冲突和保留路径被拒绝。
- [ ] 统一入口分别测公开、仅成员和密码。匿名访问、错误密码、正确密码、改密、撤权后重新验证。单端渠道独立设置访问模式与别名，开启分享且有别名时同步显示原始短链接。参见[统一安装地址](unified-install-links.md)。
- [ ] 桌面二维码和平台选择、手机自动识别、可切换平台、空渠道和无安装包提示均正常。测试 iOS 清单与限时票据、Android 下载、历史版本和中文文件名。
- [ ] 对每种存储做完整下载和单段 Range，核对字节数及 SHA-256。阿里云默认域名的包走 Zealot 票据流式转发，过期、错误对象和缺失票据不可下载。其他自定义公开域名或签名链接按原策略直连。

## 5. 迁移、清理、备份和通知

- [ ] 换桶后由管理员打开未归档应用，看到源桶、目标桶和剩余数。启动后台迁移后可关页，重新进入查看进度。复制并校验后才切换，失败可重试，不新增版本。中途再换目标时不写回过时引用。
- [ ] 应用页仅迁安装包，图标和调试文件另行操作。完成后显示「迁移完成，是否删除旧桶文件？」。未确认不自动删除，确认后按配置保护期保留，默认 37 天。实际清理前再次检查引用。参见[跨桶迁移](object-migration.md)。
- [ ] 对账区分废弃分片、活动上传、无引用对象及备份引用。恢复模式不清理。用旧备份验证保护期内的对象仍可取回。验证定时任务注册与执行。参见[存储对账](storage-reconciliation.md)。
- [ ] 远程数据库备份只能写私有存储，下载校验、保留份数和独立恢复均成功。加密备份覆盖数据库、配置、密钥、卷、镜像和对象。参见[恢复流程](database-recovery.md)。
- [ ] Webhook 的创建、共享、启停、测试和日志按应用授权。校验上传、下载、更新事件绑定正确版本，默认字段和自定义模板正确，重复任务去重，不确定投递由人工重试。恢复模式不发送。参见[投递记录](webhook-delivery.md)。

## 6. 可重复的隔离测试

只在独立开发机、全新 Compose 项目和测试凭据下运行。在 Conda 环境准备已校验的测试包。容器不发布端口。CI 使用同一份候选源码，保留具体提交和测试汇总。以下命令从仓库根目录执行。

```sh
conda run -n base python test/s3/fetch_fixtures.py
docker build -f Dockerfile.s3 --build-arg VCS_REF="$(git rev-parse HEAD)" -t zealot-s3:test .
docker compose -f test/s3/compose.yaml -p zealot-fork-review up -d --wait postgres minio
fork_review_runner() {
  docker compose -f test/s3/compose.yaml -p zealot-fork-review run --rm -T --no-deps "$@"
}
fork_review_runner runner bundle exec rails db:prepare
fork_review_runner runner bundle exec rails runner test/s3/bootstrap.rb
fork_review_runner runner bundle exec rails runner test/s3/fork_regression.rb
fork_review_runner runner bundle exec rails runner test/s3/integration.rb
fork_review_runner -e ZEALOT_STORAGE=file runner bundle exec rails runner test/s3/local_regression.rb
fork_review_runner -e ZEALOT_POSTGRES_DB_NAME=fork_legacy_links runner sh -ec '
  bundle exec rails db:prepare
  bundle exec rails runner test/s3/prepare_legacy_links.rb
  bundle exec rails runner test/s3/unified_install_links.rb
'
fork_review_runner -e ZEALOT_POSTGRES_DB_NAME=clientaudit -e ZEALOT_DIRECT_TEST_ENDPOINT=http://127.0.0.1:3000 runner sh -ec '
  bundle exec rails db:prepare
  ZEALOT_JOB_EXECUTION_MODE=async bundle exec puma -C config/puma.rb >/tmp/fork-puma.log 2>&1 &
  server=$!
  trap "kill $server || true" EXIT
  for i in $(seq 1 60); do
    grep -q "Listening on" /tmp/fork-puma.log && break
    sleep 1
  done
  grep -q "Listening on" /tmp/fork-puma.log
  bundle exec rails runner test/s3/multipart.rb -n /test_live_ruby_client/
'
node --test test/js/*.mjs
```

- [ ] 每条命令单独核对返回码。2026-12-29 基线为 76 项分叉回归、36 项安装与导航、11 项 S3 兼容、4 项客户端、1 项本地兼容、1 项存储导入，另有 6 项 JS 测试。检查用例名称和断言，不能只比较总数。聚合入口去掉继承产生的重复执行，客户端测试另跑。
- [ ] `prepare_legacy_links.rb` 只在空白专用测试库重演历史迁移。重复执行安装测试时直接运行 `unified_install_links.rb`。另用真实旧库副本演练整版升级。测试项目用完后，确认项目名再执行 `docker compose -f test/s3/compose.yaml -p zealot-fork-review down -v`。
- [ ] 按[浏览器脚本](../test/s3/browser/README.md)测试窄屏、桌面、分片失败重试、解包时关页和取消。自动化不能替代真实域名 CORS、设备安装、浏览器交互、真实 OSS/R2 接口与容量测试。按[测试说明](../test/s3/README.md)补测，记录设备和授权范围。未执行的项目明确标为未测。

## 7. 上线与回退

- [ ] 确认没有正在上传、解析和迁移的任务。校验加密备份能解密并在独立库恢复。涉及结构变更时停写并做最终一致性备份。保存旧镜像、配置和对象恢复点。
- [ ] 只更新 Zealot，继续使用原数据库、网络和数据卷。核对实际运行镜像、提交、静态资源、健康检查、GoodJob 队列与定时任务。核对应用权限、存储引用、旧安装地址和真实包摘要。
- [ ] 从管理员、分组管理员、查看者、未授权用户和匿名访问者角度核对页面。保存一项设置并重新打开检查，在隔离环境验证撤销操作。检查日志没有新增异常。
- [ ] 失败时停止继续写入。纯页面变更可切回上一镜像。若数据库结构或对象绑定已变化，先保存增量并在独立环境恢复配套数据库、配置与对象，核对后再切回。将遗漏项加入本页和回归测试。

## 8. 评估合并难度

先在临时副本中确认共同基线，用 Git 的 ort 策略试合并，不在生产工作目录执行。记录双方修改的相同路径、未合并文件和文本冲突块。移动和删除冲突可能没有文本标记。自动合并成功后仍要核对上面的业务行为。

| 旧分叉 | 官方目标 | 未合并文件 | 文本冲突块 |
| --- | --- | ---: | ---: |
| 6.2.2 S3 · fffe3d628 | 7.0.0 · dc57cad66 | 89 | 124 |
| 6.2.2 S3 · fffe3d628 | 7.1.0 · 1e92b6387 | 90 | 128 |

两次均从同一旧分叉独立试合并，不能用两行相减推算小版本升级的冲突数。旧分叉的 6.2.2 与官方历史没有共同提交，已核对 `4e60b2335` 与 `3cf2f74b5` 的 Git 文件树完全相同，在临时副本将旧分叉快照接到后者作为三方基线。当前分叉已包含官方 7.1.0 的历史，以后优先使用真实 merge-base。

7.1.0 试合并中，78 个文件有内容冲突，9 个涉及修改与删除，3 个涉及文件位置。其中页面 30 个、控制器 20 个、模型 9 个、权限策略 8 个。优先人工核对权限和令牌、下载与上传授权、迁移和任务队列，再检查页面入口。新增功能尽量放在独立服务、局部模板和测试中，减少直接改动上游公共文件。
