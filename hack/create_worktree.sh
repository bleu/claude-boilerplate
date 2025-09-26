#!/bin/bash

# create_worktree.sh - Create a new worktree for development work
# Usage: ./create_worktree.sh [worktree_name] [base_branch]
# If no name provided, generates a unique human-readable one
# If no base branch provided, uses current branch

set -e  # Exit on any error


# Function to generate a unique worktree name
generate_unique_name() {
    local adjectives=("swift" "bright" "clever" "smooth" "quick" "clean" "sharp" "neat" "cool" "fast")
    local nouns=("fix" "task" "work" "dev" "patch" "branch" "code" "build" "test" "run")

    local adj=${adjectives[$RANDOM % ${#adjectives[@]}]}
    local noun=${nouns[$RANDOM % ${#nouns[@]}]}
    local timestamp=$(date +%H%M)

    echo "${adj}_${noun}_${timestamp}"
}

# Get worktree name from parameter or generate one
WORKTREE_NAME=${1:-$(generate_unique_name)}

# Get base branch from second parameter or use current branch
BASE_BRANCH=${2:-$(git branch --show-current)}

# Get base directory name (should be 'humanlayer')
REPO_BASE_NAME=$(basename "$(pwd)")

if [ ! -z "$HUMANLAYER_WORKTREE_OVERRIDE_BASE" ]; then
    WORKTREE_DIR_NAME="${WORKTREE_NAME}"
    WORKTREES_BASE="${HUMANLAYER_WORKTREE_OVERRIDE_BASE}"
else
    WORKTREE_DIR_NAME="${WORKTREE_NAME}"
    WORKTREES_BASE="$HOME/projects/novagestao"
fi

WORKTREE_PATH="${WORKTREES_BASE}/${WORKTREE_DIR_NAME}"

echo "🌳 Creating worktree: ${WORKTREE_NAME}"
echo "📁 Location: ${WORKTREE_PATH}"

# Check if worktrees base directory exists
if [ ! -d "$WORKTREES_BASE" ]; then
    echo "❌ Error: Directory $WORKTREES_BASE does not exist."
    echo "   Please create it first: mkdir -p $WORKTREES_BASE"
    exit 1
fi

# Check if worktree already exists
if [ -d "$WORKTREE_PATH" ]; then
    echo "❌ Error: Worktree directory already exists: $WORKTREE_PATH"
    exit 1
fi

# Display base branch info
echo "🔀 Creating from branch: ${BASE_BRANCH}"

# Create worktree (creates branch if it doesn't exist)
if git show-ref --verify --quiet "refs/heads/${WORKTREE_NAME}"; then
    echo "📋 Using existing branch: ${WORKTREE_NAME}"
    git worktree add "$WORKTREE_PATH" "$WORKTREE_NAME"
else
    echo "🆕 Creating new branch: ${WORKTREE_NAME}"
    git worktree add -b "$WORKTREE_NAME" "$WORKTREE_PATH" "$BASE_BRANCH"
fi

# Copy .claude directory if it exists
if [ -d ".claude" ]; then
    echo "📋 Copying .claude directory..."
    cp -r .claude "$WORKTREE_PATH/"
fi

# Copy .envrc if it exists
if [ -f ".envrc" ]; then
    echo "🔐 Copying .envrc file..."
    cp .envrc "$WORKTREE_PATH/"
fi

# Copy Rails backend .env if it exists
if [ -f "apps/rails-backend/.env" ]; then
    echo "🔐 Copying Rails .env file..."
    cp apps/rails-backend/.env "$WORKTREE_PATH/apps/rails-backend/"

    # Update database name in .env to use worktree-specific database
    echo "🗄️ Configuring worktree-specific database..."
    # Replace hyphens with underscores for valid DB name
    DB_SUFFIX=$(echo "${WORKTREE_NAME}" | tr '-' '_')

    # Check if PRIMARY_DATABASE_DB exists in .env, if so update it, otherwise append it
    if grep -q "^PRIMARY_DATABASE_DB=" "$WORKTREE_PATH/apps/rails-backend/.env"; then
        sed -i.bak "s/^PRIMARY_DATABASE_DB=.*/PRIMARY_DATABASE_DB=novagestao_${DB_SUFFIX}/" "$WORKTREE_PATH/apps/rails-backend/.env"
    else
        echo "PRIMARY_DATABASE_DB=novagestao_${DB_SUFFIX}" >> "$WORKTREE_PATH/apps/rails-backend/.env"
    fi

    # Also update queue database if it exists
    if grep -q "^QUEUE_DATABASE_DB=" "$WORKTREE_PATH/apps/rails-backend/.env"; then
        sed -i.bak "s/^QUEUE_DATABASE_DB=.*/QUEUE_DATABASE_DB=novagestao_${DB_SUFFIX}_queue/" "$WORKTREE_PATH/apps/rails-backend/.env"
    else
        echo "QUEUE_DATABASE_DB=novagestao_${DB_SUFFIX}_queue" >> "$WORKTREE_PATH/apps/rails-backend/.env"
    fi

    # Clean up backup files
    rm -f "$WORKTREE_PATH/apps/rails-backend/.env.bak"

    echo "   Database: novagestao_${DB_SUFFIX}"
fi

# Copy Rails master key if it exists (critical for Rails to start)
if [ -f "apps/rails-backend/config/master.key" ]; then
    echo "🔑 Copying Rails master key..."
    cp apps/rails-backend/config/master.key "$WORKTREE_PATH/apps/rails-backend/config/"
fi

# Change to worktree directory
cd "$WORKTREE_PATH"

# Allow direnv if .envrc was copied
if [ -f ".envrc" ] && command -v direnv >/dev/null 2>&1; then
    echo "🔐 Allowing direnv..."
    direnv allow .
fi

echo "🔧 Setting up worktree dependencies..."
if ! make setup; then
    echo "❌ Setup failed. Cleaning up worktree..."
    cd - > /dev/null
    git worktree remove --force "$WORKTREE_PATH"
    git branch -D "$WORKTREE_NAME" 2>/dev/null || true
    echo "❌ Not allowed to create worktree from a branch that isn't passing setup."
    exit 1
fi

# echo "🧪 Verifying worktree with checks and tests..."
# temp_output=$(mktemp)
# if make check test > "$temp_output" 2>&1; then
#     rm "$temp_output"
#     echo "✅ All checks and tests pass!"
# else
#     cat "$temp_output"
#     rm "$temp_output"
#     echo "❌ Checks and tests failed. Cleaning up worktree..."
#     cd - > /dev/null
#     git worktree remove --force "$WORKTREE_PATH"
#     git branch -D "$WORKTREE_NAME" 2>/dev/null || true
#     echo "❌ Not allowed to create worktree from a branch that isn't passing checks and tests."
#     exit 1
# fi

# Initialize thoughts (non-interactive mode with hardcoded directory)
# echo "🧠 Initializing thoughts..."
# cd "$WORKTREE_PATH"
# if humanlayer thoughts init --directory humanlayer > /dev/null 2>&1; then
#     echo "✅ Thoughts initialized!"
#     # Run sync to create searchable directory
#     if humanlayer thoughts sync > /dev/null 2>&1; then
#         echo "✅ Thoughts searchable index created!"
#     else
#         echo "⚠️  Could not create searchable index. Run 'humanlayer thoughts sync' manually."
#     fi
# else
#     echo "⚠️  Could not initialize thoughts automatically. Run 'humanlayer thoughts init' manually."
# fi

# Return to original directory
cd - > /dev/null

echo "✅ Worktree created successfully!"
echo "📁 Path: ${WORKTREE_PATH}"
echo "🔀 Branch: ${WORKTREE_NAME}"
echo ""
echo "To work in this worktree:"
echo "  cd ${WORKTREE_PATH}"
echo ""
echo "To remove this worktree later:"
echo "  git worktree remove ${WORKTREE_PATH}"
echo "  git branch -D ${WORKTREE_NAME}"
