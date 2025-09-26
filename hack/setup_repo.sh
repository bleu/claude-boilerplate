#!/bin/bash

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo ""
echo "========================================="
echo "  NovaGestão Monorepo Setup"
echo "========================================="
echo ""

# Check required tools
check_command() {
    if command -v $1 &> /dev/null; then
        echo -e "${GREEN}✅${NC} $1 is installed"
    else
        echo -e "${RED}❌${NC} $1 is not installed"
        echo "   Please install $1 first"
        exit 1
    fi
}

echo "🔍 Checking required tools..."
check_command ruby
check_command bundle
check_command node
check_command pnpm
check_command psql
check_command git

# Setup Rails backend
echo ""
echo "📦 Setting up Rails backend..."
cd apps/rails-backend

if [ ! -f .env ]; then
    if [ -f .env.example ]; then
        cp .env.example .env
        echo -e "${YELLOW}⚠️${NC}  Created .env from .env.example - please update with your values"
    else
        echo -e "${YELLOW}⚠️${NC}  No .env file found - please create one"
    fi
fi

echo "Installing Ruby dependencies..."
bundle install

echo "Setting up database..."
# Try to check if database exists by attempting to connect
if bin/rails runner "ActiveRecord::Base.connection.active?" 2>/dev/null; then
    echo "Database exists, running migrations..."
    bin/rails db:migrate
else
    echo "Creating or preparing database..."
    bin/rails db:prepare
fi

# Setup TypeScript frontend
echo ""
echo "⚛️ Setting up TypeScript frontend..."
cd ../../apps/frontend

if [ ! -f .env.local ]; then
    if [ -f .env.example ]; then
        cp .env.example .env.local
        echo -e "${YELLOW}⚠️${NC}  Created .env.local from .env.example - please update with your values"
    else
        echo -e "${YELLOW}⚠️${NC}  No .env.local file found - please create one"
    fi
fi

echo "Installing Node dependencies..."
pnpm install

# Generate GraphQL types
echo ""
echo "🔄 Generating GraphQL types..."
cd ../rails-backend
bundle exec rake graphql:schema:dump

cd ../frontend
if [ -f "package.json" ] && grep -q "graphql-codegen" package.json; then
    pnpm graphql-codegen
fi

# Back to root
cd ../..

echo ""
echo -e "${GREEN}=========================================${NC}"
echo -e "${GREEN}  ✅ Setup Complete!${NC}"
echo -e "${GREEN}=========================================${NC}"
echo ""
echo "You can now run:"
echo "  make dev        - Start all development servers"
echo "  make test       - Run all tests"
echo "  make check      - Run code quality checks"
echo "  make help       - Show all available commands"
echo ""