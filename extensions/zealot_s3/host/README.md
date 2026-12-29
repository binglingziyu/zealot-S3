# IPA 发布校验

分片上传由 ProcessUploadJob 检查，旧网页和上传 API 走 ReleaseUploadService。检测依据包含文件名、渠道和实际解析平台。检查压缩包目录及展开限制，拒绝应用中的 AppleDouble、.DS_Store 和相关 __MACOSX 目录。原包不做修改。Mac 校验进程仅访问专用临时目录，不开网络端口，不执行 IPA 内的程序。

每次校验单独生成工作目录，容器写完 Bundle.app 后创建 ready 文件。Mac 使用系统 codesign 核对所有架构、嵌套签名、资源封印和 Apple 签名要求。容器读取结果后清理目录。验签最多 55 秒，容器等待最多 75 秒，异常中断超过两小时的目录由校验进程回收。服务未配置、超时或校验失败均禁止发布。临时故障可重试，文件错误需要上传修正后的包。

本检查不确认具体设备的 UDID、描述文件有效期、在线吊销、系统版本或设备安装策略。已有版本不会被修改或重新发布。

## 本机隔离复检

在 Mac 上从仓库根目录启动一个前台进程，保持运行至测试结束。test/s3/compose.yaml 只向 runner 挂载此目录。禁止复用生产队列。

\`\`\`sh
mkdir -p -m 700 tmp/ipa-queue
/usr/bin/ruby --disable-gems extensions/zealot_s3/host/ipa_verifier.rb "$PWD/tmp/ipa-queue"
\`\`\`

运行[复检清单](../../../docs/s3-merge-checklist.md)中的 fork_regression.rb。其中 ipa_validation.rb 使用公开测试样本构造 AppleDouble 和未签名资源，分别验证 API 返回 422、直传失败及版本数不增加。浏览器可用 test/s3/browser/ipa.cjs，需在空白测试渠道先运行 setup.rb 并设置 IPA_TEST_DIR，目录内准备 metadata.ipa、broken.ipa、canonical.ipa 三份样本。禁止提交业务 IPA。

## Mac 部署

在宿主机专用目录下建立 ipa-verifier/queue，权限 0700。将 ipa_verifier.rb 放在 ipa-verifier 下，脚本与 LaunchAgent 配置均放在容器挂载目录外。将示例 plist 中的 __BASE__ 替换为宿主机部署根目录绝对路径，校验后安装到当前用户的 Library/LaunchAgents。使用 launchctl bootstrap 加载。LaunchAgent 依赖对应用户的图形会话。

仅把 queue 作为可读写目录挂载到 Zealot 容器的 /ipa-queue，并设置 ZEALOT_IPA_QUEUE=/ipa-queue。不要挂载宿主机其他目录或 Docker 套接字。启动后用有效包和签名损坏包分别核对结果。Linux 单机缺少 Mac 校验进程时无法发布 IPA。备份应保留脚本、plist 和 Compose 配置，临时解包目录不备份。
