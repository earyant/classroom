#!/bin/bash
# 🏫 学校班级 · 安装脚本
# 用法：./install.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "🏫 学校班级 · 安装程序"
echo "========================"
echo ""

# 检查 OpenClaw 是否安装
if ! command -v openclaw &> /dev/null; then
    echo "❌ 未检测到 OpenClaw，请先安装："
    echo "   brew install openclaw"
    echo "   或访问：https://openclaw.ai"
    exit 1
fi

echo "✅ OpenClaw 已安装：$(openclaw --version)"
echo ""

# 检查是否已配置 API Key
echo "📋 检查 API Key 配置..."
MAIN_AUTH=$(find ~/.openclaw/agents -name auth-profiles.json 2>/dev/null | head -1)
if [[ -z "$MAIN_AUTH" ]]; then
    echo "⚠️  未检测到 API Key 配置"
    echo ""
    echo "请先配置至少一个 Agent 的 API Key："
    echo "   openclaw agents add teacher"
    echo ""
    read -p "配置完成后按回车继续..."
    MAIN_AUTH=$(find ~/.openclaw/agents -name auth-profiles.json 2>/dev/null | head -1)
    if [[ -z "$MAIN_AUTH" ]]; then
        echo "❌ 仍未检测到 API Key，退出安装"
        exit 1
    fi
fi
echo "✅ API Key 已配置"
echo ""

# 创建 Agent 工作空间
echo "🏫 创建班级工作空间..."
AGENTS=("teacher" "study_commissar" "discipline_commissar" "life_commissar" "chinese_rep" "math_rep" "english_rep")
AGENT_LABELS=("班主任" "学习委员" "纪律委员" "生活委员" "语文课代表" "数学课代表" "英语课代表")

for i in "${!AGENTS[@]}"; do
    agent_id="${AGENTS[$i]}"
    agent_label="${AGENT_LABELS[$i]}"

    echo "   创建 ${agent_label} (${agent_id})..."

    # 检查是否已存在
    if [[ -d "$HOME/.openclaw/agents/$agent_id" ]]; then
        echo "   ⚠️  ${agent_label} 已存在，跳过创建"
        continue
    fi

    # 创建工作空间
    openclaw agents add "$agent_id" --non-interactive 2>/dev/null || {
        # 如果失败，手动创建目录结构
        mkdir -p "$HOME/.openclaw/agents/$agent_id/agent"
        mkdir -p "$HOME/.openclaw/agents/$agent_id/skills"
    }

    # 复制 SOUL.md
    if [[ -d "$HOME/.openclaw/agents/$agent_id" ]]; then
        cp "agents/$agent_id/SOUL.md" "$HOME/.openclaw/agents/$agent_id/" 2>/dev/null || true
    fi

    # 同步 API Key
    if [[ -n "$MAIN_AUTH" ]] && [[ -d "$HOME/.openclaw/agents/$agent_id/agent" ]]; then
        cp "$MAIN_AUTH" "$HOME/.openclaw/agents/$agent_id/agent/auth-profiles.json" 2>/dev/null || true
    fi
done

echo "✅ 班级工作空间创建完成"
echo ""

# 注册 Agent 到 openclaw.json
echo "📜 注册班级到 openclaw.json..."

OCLAW_CONFIG="$HOME/.openclaw/openclaw.json"

if [[ ! -f "$OCLAW_CONFIG" ]]; then
    echo "   创建 openclaw.json..."
    cat > "$OCLAW_CONFIG" << 'EOF'
{
  "agents": [],
  "permissions": {},
  "skills": {}
}
EOF
fi

# 使用 Python 脚本注册 Agent
python3 - << 'PYTHON_SCRIPT'
import json
import os
from pathlib import Path

config_path = Path.home() / '.openclaw' / 'openclaw.json'

# 读取配置
if config_path.exists():
    with open(config_path) as f:
        config = json.load(f)
else:
    config = {"agents": [], "permissions": {}, "skills": {}}

# 学校班级角色定义
classroom_roles = [
    {"id": "teacher", "label": "班主任", "description": "总协调/任务分配"},
    {"id": "study_commissar", "label": "学习委员", "description": "进度跟踪/作业催收"},
    {"id": "discipline_commissar", "label": "纪律委员", "description": "质量检查/规范维护"},
    {"id": "life_commissar", "label": "生活委员", "description": "资源管理/后勤保障"},
    {"id": "chinese_rep", "label": "语文课代表", "description": "文档编写/记录整理"},
    {"id": "math_rep", "label": "数学课代表", "description": "逻辑推理/算法实现"},
    {"id": "english_rep", "label": "英语课代表", "description": "翻译/国际化"},
]

# 权限矩阵（全班可以互相协作）
permissions = {
    "teacher": ["study_commissar", "discipline_commissar", "life_commissar", "chinese_rep", "math_rep", "english_rep"],
    "study_commissar": ["teacher", "discipline_commissar", "life_commissar", "chinese_rep", "math_rep", "english_rep"],
    "discipline_commissar": ["teacher", "study_commissar", "life_commissar", "chinese_rep", "math_rep", "english_rep"],
    "life_commissar": ["teacher", "study_commissar", "discipline_commissar", "chinese_rep", "math_rep", "english_rep"],
    "chinese_rep": ["teacher", "study_commissar", "discipline_commissar", "life_commissar", "math_rep", "english_rep"],
    "math_rep": ["teacher", "study_commissar", "discipline_commissar", "life_commissar", "chinese_rep", "english_rep"],
    "english_rep": ["teacher", "study_commissar", "discipline_commissar", "life_commissar", "chinese_rep", "math_rep"],
}

# 添加 Agent
existing_ids = {a.get("id") for a in config.get("agents", [])}
for role in classroom_roles:
    if role["id"] not in existing_ids:
        config.setdefault("agents", []).append({
            "id": role["id"],
            "label": role["label"],
            "description": role["description"],
            "allowAgents": permissions.get(role["id"], []),
        })
        print(f"   注册 {role['label']} ({role['id']})")

# 保存配置
with open(config_path, "w") as f:
    json.dump(config, f, indent=2, ensure_ascii=False)

print("✅ 班级注册完成")
PYTHON_SCRIPT

echo ""

# 安装 Skills
echo "🏫 安装班级技能..."

SKILLS_DIR="$SCRIPT_DIR/skills"
if [[ -d "$SKILLS_DIR" ]]; then
    for skill_dir in "$SKILLS_DIR"/*/; do
        skill_name=$(basename "$skill_dir")
        echo "   安装技能：$skill_name"

        # 复制技能到各 Agent 的 skills 目录
        for agent_id in "${AGENTS[@]}"; do
            agent_skills="$HOME/.openclaw/agents/$agent_id/skills"
            if [[ -d "$agent_skills" ]]; then
                cp -r "$skill_dir" "$agent_skills/" 2>/dev/null || true
            fi
        done
    done
    echo "✅ 技能安装完成"
else
    echo "⚠️  技能目录不存在，跳过技能安装"
fi

echo ""

# 创建数据目录
echo "📁 初始化数据目录..."
mkdir -p "$SCRIPT_DIR/data"
mkdir -p "$SCRIPT_DIR/logs"
echo "✅ 数据目录初始化完成"
echo ""

# 输出使用说明
echo "========================"
echo "🎉 学校班级安装完成!"
echo ""
echo "📋 下一步:"
echo ""
echo "1. 启动 OpenClaw Gateway:"
echo "   openclaw gateway start"
echo ""
echo "2. 配置消息渠道 (可选):"
echo "   openclaw channels add --type feishu --agent teacher"
echo ""
echo "3. 下达任务:"
echo "   给 teacher Agent 发送消息即可"
echo ""
echo "📚 班级已就绪，同学们准备好做作业了!"
echo ""
