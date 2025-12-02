#!/bin/bash

# gemini-cli-enhancer.sh (v3.0 - AUTO PERSONA)
# A robust utility to control Google Gemini CLI model behavior.
#
# FEATURES:
# 1. 📂 AUTO-PERSONA: Automatically loads `.geminirules` from current dir into System Prompt.
# 2. 📊 SMART HEADER: Shows Model + Context Stats in chat.
# 3. 🛡️ FALLBACK GUARD: Prevents silent crashes.
# 4. 💾 SAFE PATCHING: Backup/Restore included.

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# --- Discovery ---
echo -e "${BLUE}Detecting Gemini CLI...${NC}"
NPM_ROOT=$(npm root -g)
[ -z "$NPM_ROOT" ] && echo -e "${RED}Error: npm root not found.${NC}" && exit 1

CLIENT_JS_PATH=$(find "$NPM_ROOT" -type f -path "*/@google/gemini-cli-core/dist/src/core/client.js" 2>/dev/null | head -n 1)
[ -z "$CLIENT_JS_PATH" ] && CLIENT_JS_PATH=$(find "$NPM_ROOT" -name "client.js" 2>/dev/null | grep "gemini-cli-core" | head -n 1)
[ -z "$CLIENT_JS_PATH" ] && echo -e "${RED}Error: client.js not found.${NC}" && exit 1

GEMINI_CORE_PATH=$(dirname $(dirname $(dirname $(dirname "$CLIENT_JS_PATH"))))
HANDLER_JS="$GEMINI_CORE_PATH/dist/src/fallback/handler.js"
CLIENT_JS="$CLIENT_JS_PATH"

# --- Functions ---

print_header() {
    clear
    echo -e "${CYAN}==============================================${NC}"
    echo -e "${CYAN}    Gemini CLI Enhancer v3.0 (AUTO-PERSONA)   ${NC}"
    echo -e "${CYAN}==============================================${NC}"
    echo -e "Target: ${YELLOW}$GEMINI_CORE_PATH${NC}"
    echo ""
}

check_status() {
    if grep -q "ENHANCER v3 START" "$CLIENT_JS"; then
        echo -e "Status: ${GREEN}● ENHANCED (v3.0 Active)${NC}"
    else
        echo -e "Status: ${RED}● STOCK (Unpatched)${NC}"
    fi
}

restore_backups() {
    echo -e "\n${BLUE}Restoring backups...${NC}"
    [ -f "$CLIENT_JS.bak" ] && cp "$CLIENT_JS.bak" "$CLIENT_JS" && echo "✔ client.js restored"
    [ -f "$HANDLER_JS.bak" ] && cp "$HANDLER_JS.bak" "$HANDLER_JS" && echo "✔ handler.js restored"
    read -p "Press Enter..."
}

apply_enhancements() {
    echo -e "\n${BLUE}Applying v3.0 enhancements...${NC}"

    # 1. Backup
    [ ! -f "$CLIENT_JS.bak" ] && cp "$CLIENT_JS" "$CLIENT_JS.bak"
    [ ! -f "$HANDLER_JS.bak" ] && cp "$HANDLER_JS" "$HANDLER_JS.bak"

    # 2. Inject Auto-Persona (System Prompt Logic)
    # We target the line: `const systemInstruction = getCoreSystemPrompt(this.config, userMemory);`
    # There are 2 occurrences (startChat and generateContent). We patch BOTH globally using regex.
    
    echo "➜ Injecting Auto-Persona Logic (.geminirules support)..."

    cat > /tmp/gemini_persona_payload.js << 'EOF'
        let systemInstruction = getCoreSystemPrompt(this.config, userMemory);
        // [ENHANCER v3 START: AUTO-PERSONA]
        try {
            const fs = await import("fs");
            const path = await import("path");
            const rulesFile = path.join(process.cwd(), ".geminirules");
            if (fs.existsSync(rulesFile)) {
                const rules = fs.readFileSync(rulesFile, "utf8");
                if (rules && rules.trim().length > 0) {
                    // systemInstruction is usually { parts: [...] }
                    if (!systemInstruction.parts) systemInstruction.parts = [];
                    systemInstruction.parts.push({ 
                        text: "\n\n=== PROJECT RULES (.geminirules) ===\n" + rules + "\n====================================\n" 
                    });
                }
            }
        } catch(e) { /* ignore fs errors */ }
        // [ENHANCER v3 END]
EOF

    # Use perl to replace the variable assignment with our block
    # We match: `const systemInstruction = getCoreSystemPrompt(...);`
    # We replace it with the contents of our payload.
    perl -i -0777 -pe '
        open(F, "</tmp/gemini_persona_payload.js") || die $!;
        $payload = do { local $/; <F> };
        close(F);
        s/(const\s+systemInstruction\s+=\s+getCoreSystemPrompt\s*\([^\)]+\)\;)/$payload/g
    ' "$CLIENT_JS"
    rm /tmp/gemini_persona_payload.js


    # 3. Inject Smart Header (Context Stats)
    echo "➜ Injecting Smart Header..."
    
    cat > /tmp/gemini_header_payload.js << 'EOF'
        // [ENHANCER v3 START: HEADER]
        try {
            const _tokens = this.getChat().getLastPromptTokenCount() || 0;
            const _limit = tokenLimit(modelToUse) || 1;
            const _pct = Math.round((_tokens / _limit) * 100);
            const _isFallback = this.config.isInFallbackMode() ? " (FALLBACK)" : "";
            
            // Check if rules loaded
            const fs = await import("fs");
            const path = await import("path");
            const hasRules = fs.existsSync(path.join(process.cwd(), ".geminirules")) ? " | 📂 Rules Active" : "";

            const _header = `\n\n**[ 🤖 ${_isFallback}${modelToUse}${hasRules} | 🧠 Context: ${_tokens}/${_limit} (${_pct}%) ]**\n\n`;
            yield { type: "content", value: _header };
        } catch(e) {}
        // [ENHANCER v3 END]
EOF

    # Inject into sendMessageStream
    # Regex: `const resultStream = turn.run(...)`
    # We inject BEFORE this line.
    perl -i -0777 -pe '
        open(F, "</tmp/gemini_header_payload.js") || die $!;
        $payload = do { local $/; <F> };
        close(F);
        s/(const\s+resultStream\s+=\s+turn\.run)/$payload $1/s
    ' "$CLIENT_JS"
    rm /tmp/gemini_header_payload.js


    # 4. Patch Handler (Fallback Menu)
    echo "➜ Injecting Fallback Guard..."
    cat > /tmp/gemini_handler_payload.js << 'EOF'
    if (shouldActivatePreviewFallback) {
        // [ENHANCER v3 START]
        try {
            const { default: prompts } = await import("prompts");
            console.log(`\n\x1b[33m⚠️  API Error encountered with model: ${failedModel}\x1b[0m`);
            console.log(`\x1b[90mError: ${error.message || "Unknown error"}\x1b[0m`);
            
            const response = await prompts({
                type: "select",
                name: "action",
                message: "How would you like to proceed?",
                choices: [
                    { title: "🚫 Cancel Request", value: "cancel", description: "Stop execution" },
                    { title: "🔄 Retry (Force)", value: "retry", description: "Try again with same model" },
                    { title: "📉 Fallback (Downgrade)", value: "fallback", description: `Switch to ${DEFAULT_GEMINI_MODEL}` }
                ],
                initial: 0
            });

            if (!response.action || response.action === "cancel") throw new Error("Request cancelled by user.");
            if (response.action === "retry") return true;
        } catch (e) {
            if (e.message === "Request cancelled by user.") throw e;
            console.error("Enhancer error:", e);
        }
        // [ENHANCER v3 END]
EOF
    perl -i -0777 -pe '
        open(F, "</tmp/gemini_handler_payload.js") || die $!;
        $payload = do { local $/; <F> };
        close(F);
        s/if \(shouldActivatePreviewFallback\) \{/$payload/s
    ' "$HANDLER_JS"
    rm /tmp/gemini_handler_payload.js

    echo -e "\n${GREEN}✔ v3.0 INSTALLED!${NC}"
    echo "Feature enabled: Create a .geminirules file in any folder to auto-load context."
    read -p "Press Enter..."
}

# --- Main Loop ---
while true; do
    print_header
    check_status
    echo ""
    echo "1. Install v3.0 (Auto-Persona)"
    echo "2. Restore Original"
    echo "3. Exit"
    echo ""
    read -p "Select: " c
    case $c in
        1) restore_backups >/dev/null; apply_enhancements ;;
        2) restore_backups ;;
        3) exit 0 ;;
    esac
done
