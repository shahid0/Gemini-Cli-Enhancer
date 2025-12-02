#!/bin/bash

# gemini-cli-enhancer.sh
# A robust utility to control Google Gemini CLI model behavior.
# Features:
# 1. Visual indicator of the ACTUAL model being used per request.
# 2. Intercepts "Silent Fallbacks" (downgrades) and asks for user permission.
# 3. Backup and Restore functionality.

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Locate Gemini CLI Core Package
echo -e "${BLUE}Detecting Gemini CLI installation...${NC}"

# 1. Get global npm root
NPM_ROOT=$(npm root -g)
if [ -z "$NPM_ROOT" ]; then
    echo -e "${RED}Error: Could not determine npm global root.${NC}"
    exit 1
fi
echo "npm root: $NPM_ROOT"

# 2. Find the core package directory (where client.js lives)
# We search for the specific file structure 'dist/src/core/client.js' to be precise
CLIENT_JS_PATH=$(find "$NPM_ROOT" -type f -path "*/@google/gemini-cli-core/dist/src/core/client.js" 2>/dev/null | head -n 1)

if [ -z "$CLIENT_JS_PATH" ]; then
     # Try looser search if precise path failed (e.g. different version structure)
     CLIENT_JS_PATH=$(find "$NPM_ROOT" -name "client.js" 2>/dev/null | grep "gemini-cli-core" | head -n 1)
fi

if [ -z "$CLIENT_JS_PATH" ]; then
    echo -e "${RED}Error: Could not locate 'client.js' in gemini-cli-core package.${NC}"
    echo "Searched inside: $NPM_ROOT"
    exit 1
fi

# 3. Derive other paths
GEMINI_CORE_PATH=$(dirname $(dirname $(dirname $(dirname "$CLIENT_JS_PATH"))))
HANDLER_JS="$GEMINI_CORE_PATH/dist/src/fallback/handler.js"
CLIENT_JS="$CLIENT_JS_PATH"

echo "Core Path: $GEMINI_CORE_PATH"
echo "Client JS: $CLIENT_JS"
echo "Handler JS: $HANDLER_JS"

if [ ! -f "$HANDLER_JS" ]; then
    echo -e "${RED}Error: handler.js not found at expected location: $HANDLER_JS${NC}"
    exit 1
fi

# --- Functions ---

print_header() {
    clear
    echo -e "${CYAN}==============================================${NC}"
    echo -e "${CYAN}       Gemini CLI User Enhancer Tool          ${NC}"
    echo -e "${CYAN}==============================================${NC}"
    echo -e "Target: ${YELLOW}$GEMINI_CORE_PATH${NC}"
    echo ""
}

check_status() {
    if grep -q "Active Model" "$CLIENT_JS"; then
        echo -e "Status: ${GREEN}● ENHANCED${NC}"
    else
        echo -e "Status: ${RED}● STOCK (Unpatched)${NC}"
    fi
}

restore_backups() {
    echo -e "\n${BLUE}Restoring backups...${NC}"
    if [ -f "$CLIENT_JS.bak" ]; then
        cp "$CLIENT_JS.bak" "$CLIENT_JS"
        echo -e "✔ client.js restored"
    else
        echo -e "${YELLOW}⚠ No backup found for client.js${NC}"
    fi

    if [ -f "$HANDLER_JS.bak" ]; then
        cp "$HANDLER_JS.bak" "$HANDLER_JS"
        echo -e "✔ handler.js restored"
    else
        echo -e "${YELLOW}⚠ No backup found for handler.js${NC}"
    fi
    read -p "Press Enter to continue..."
}

apply_enhancements() {
    echo -e "\n${BLUE}Applying enhancements...${NC}"

    # 1. Create Backups if they don't exist
    if [ ! -f "$CLIENT_JS.bak" ]; then
        cp "$CLIENT_JS" "$CLIENT_JS.bak"
        echo -e "✔ Created backup of client.js"
    fi
    if [ ! -f "$HANDLER_JS.bak" ]; then
        cp "$HANDLER_JS" "$HANDLER_JS.bak"
        echo -e "✔ Created backup of handler.js"
    fi

    # 2. Patch client.js (Inject Model Name into Response Text)
    echo -e "➜ Patching client.js to inject model name into chat response..."
    
    # We inject a yield statement that fakes a text response chunk.
    INJECT_YIELD='yield { type: "content", value: "\\n\\n**[Active Model: " + modelToUse + (this.config.isInFallbackMode() ? " (FALLBACK)" : "") + "]**\\n\\n" };'
    
    # Use perl with loose whitespace matching (\s+)
    # Matches: const resultStream = turn.run({ model: modelToUse }, request, linkedSignal);
    perl -i -pe "s/(const\s+resultStream\s+=\s+turn\.run\(\{\s*model:\s*modelToUse\s*\}\,\s*request\,\s*linkedSignal\)\;)/$INJECT_YIELD \1/" "$CLIENT_JS"

    # 3. Patch handler.js (Intercept Fallback)
    echo -e "➜ Patching handler.js to add user control over fallbacks..."
    
    # Create a temp file for the payload to avoid shell escaping hell
    cat > /tmp/gemini_enhancer_payload.js << 'EOF'
    if (shouldActivatePreviewFallback) {
        // [ENHANCER START]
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

            if (!response.action || response.action === "cancel") {
                 throw new Error("Request cancelled by user.");
            }
            if (response.action === "retry") {
                return true; 
            }
            // If fallback, allow execution to continue
        } catch (e) {
            if (e.message === "Request cancelled by user.") throw e;
            console.error("Enhancer error:", e);
        }
        // [ENHANCER END]
EOF

    # Use perl to read the payload file and inject it
    # We assume the target line is unique enough: "if (shouldActivatePreviewFallback) {"
    perl -i -0777 -pe '
        open(F, "</tmp/gemini_enhancer_payload.js") || die $!;
        $payload = do { local $/; <F> };
        close(F);
        s/if \(shouldActivatePreviewFallback\) \{/$payload/s
    ' "$HANDLER_JS"

    rm /tmp/gemini_enhancer_payload.js

    echo -e "\n${GREEN}✔ Enhancements applied successfully!${NC}"
    read -p "Press Enter to continue..."
}

# --- Main Loop ---

while true; do
    print_header
    check_status
    echo ""
    echo "1. Apply Enhancements (Show Model + Prevent Silent Fallback)"
    echo "2. Restore Original Files (Remove Enhancements)"
    echo "3. Exit"
    echo ""
    read -p "Select an option [1-3]: " choice

    case $choice in
        1)
            restore_backups > /dev/null 2>&1 # Clean slate first to avoid double patching
            apply_enhancements
            ;;
        2)
            restore_backups
            ;;
        3)
            echo "Exiting."
            exit 0
            ;;
        *)
            echo -e "${RED}Invalid option.${NC}"
            sleep 1
            ;;
    esac
done
