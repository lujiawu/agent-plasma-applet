## Variant: Applet-only tide card

### Design stance
把潮汐工作流收敛在现有 Agent Status applet：用状态和下一步代替复杂设置页。

### Key choices
- Layout: 在当前展开面板的 Agent 统计上方增加紧凑 AI Tide 卡。
- Color: 只用状态色表达阶段；WIND_DOWN 为橙色，OFF 为灰色。
- Interaction: `检查点` 写入简短状态；`Work Shutdown` 显示完成后的 OFF 状态；`···` 展开当天边界与下一步。

### Trade-offs
- Strong at: 日常低摩擦使用、随时可见、没有独立应用或仪表盘。
- Weak at: 不承担复杂任务规划、历史分析和自由编辑；这些内容留在 TODAY/WORK_SHUTDOWN 文件。

### Best for
- 已使用 Herdr Agent Status Plasmoid，想在同一入口管理注意力边界的人。
