# PaperDesk

在 macOS 上并排阅读原始 PDF 和 Codex 回复，划选翻译、做批注，按页码核对出处。可以从 Zotero 继续阅读当前页，也可以直接打开本机文件。

[使用说明](docs/guide.zh-CN.md) · [English](docs/README.en.md) · [MIT 许可](LICENSE)

![PaperDesk 演示窗口，左侧为原始论文与翻译浮窗，右侧为两篇论文的对比表和页码引用](docs/paperdesk.png)

*截图使用项目自带的虚构论文和模拟回复。*

## 快速开始

1. 在 Apple 芯片 Mac 上使用 macOS 15 或更高版本。解压版本包，打开 `PaperDesk.app`，或按下文从源码构建。当前构建采用本地临时签名，未经 Apple 公证。
2. 选择「试读两篇示例论文」，或按 **⌘O** 打开 PDF。拖动中间分隔线调整宽度，按 **⌘⌥B** 收起对话。
3. 选中英文单词或段落即可翻译。默认使用 Apple 翻译，首次使用可在设置中准备语言包。可选的兼容 API 需要单独配置。
4. 要使用右侧对话，请先安装并登录 [Codex CLI](https://github.com/openai/codex)。PaperDesk 从本机 CLI 读取模型和思考强度。可点击回答内的页码回到原文。

**首次打开与升级**　本项目使用本地临时签名。macOS 可能提示无法验证开发者，请先核对来源与 SHA-256，参考 [Apple 的打开应用说明](https://support.apple.com/zh-cn/102445)，也可从源码构建。升级后系统可能要求重新授权钥匙串。请核对应用身份和翻译地址，再决定是否授权或重新保存密钥。

## 从 Zotero 打开

先运行一次 Mac 应用，再在 Zotero 的「工具 → 插件」中点击齿轮，选择「从文件安装插件」，打开 `PaperDesk.xpi`。重新打开已加载的 PDF 标签页。点击工具栏里的 **打开精读**，或划选一段文字后点击 **问 Codex**。选段会进入草稿，发送由你决定。

插件需要本机可访问的 PDF。Zotero 高亮和下划线以只读快照导入。新建批注保存在 PaperDesk，可导出 Markdown。当前没有双向写回。

## 阅读和核查

- **多篇对比** 支持为 2 至 26 篇论文建立独立会话，按文献代号与物理页码跳转。
- **原文与工具** 可查看全文索引覆盖情况、命令执行记录、MCP 调用、文件改动和授权请求。
- **公式与表格** 通过本地 WebKit 显示 Markdown、KaTeX 公式和高亮代码，支持复制 TeX 和保存 Markdown 笔记。
- **使用边界** OCR 可能遗漏图表和双栏内容，模型引用也可能出错。涉及结论或具体数字时，请核对原文。

## 数据流向

阅读位置、批注、索引和会话保存在 `~/Library/Application Support/PaperDesk/`。本地文件可能包含全文和工具输出。请勿把这个目录作为问题附件上传。

- 本机翻译使用系统语言包。若启用 API 自动翻译，划选的文字会发给所配置的服务。翻译客户端拒绝 HTTP 重定向，禁用 Cookie 和本地响应缓存。
- 打开对话区会启动本机 Codex CLI。发送问题时会附带页面摘录、选段和你选择的图片。Codex 可读取会话工作目录中的全文索引，并使用本机配置的工具。应用不强制启用实时搜索，检索策略由本机 Codex 决定。即使禁用了搜索，模型请求和已启用的工具仍可能联网。服务商可能收取费用。
- 处理敏感或未公开文献前，请先确认数据使用权限和服务商设置。更多说明见[文件与隐私](docs/guide.zh-CN.md#文件与隐私)。

## 构建与测试

需要支持 macOS 15 SDK 的 Swift 工具链、Node.js 和 Python 3。应用直接使用仓库里的离线渲染资源。默认构建和测试无需 npm 下载或模型账号。

```bash
./build.sh
./test.sh
./test.sh --ui
```

构建产物位于 `dist/PaperDesk.app` 和 `dist/PaperDesk.xpi`。窗口测试需要 macOS 图形会话。修改 Web 渲染代码、运行可选测试以及更新发布清单的步骤见[开发说明](docs/development.md)。

## 开源许可

PaperDesk 的自有代码采用 [MIT](LICENSE)。聊天排版复用 [Orca](https://github.com/stablyai/orca) 的部分源码，保留[原项目许可](Web/orca/LICENSE)。KaTeX 字体适用 [SIL OFL 1.1](Renderer/fonts/OFL.txt)。第三方依赖、字体与许可见 [Third-party notices](Renderer/THIRD_PARTY_NOTICES.txt)。PaperDesk 是独立项目。
