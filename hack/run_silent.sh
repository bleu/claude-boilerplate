#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Print main header
print_main_header() {
    local title="$1"
    echo ""
    echo "========================================="
    echo "  $title"
    echo "========================================="
    echo ""
}

# Print section header
print_header() {
    local section="$1"
    local title="$2"
    echo ""
    echo "📦 $section - $title"
    echo "-----------------------------------------"
}

# Run command silently or with output based on VERBOSE
run_silent() {
    local description="$1"
    local command="$2"

    if [ "$VERBOSE" = "1" ]; then
        echo "🔄 $description"
        eval "$command"
        local exit_code=$?
    else
        output=$(eval "$command" 2>&1)
        local exit_code=$?
    fi

    if [ $exit_code -eq 0 ]; then
        echo -e "${GREEN}✅${NC} $description"
    else
        echo -e "${RED}❌${NC} $description"
        if [ "$VERBOSE" != "1" ] && [ -n "$output" ]; then
            echo "$output"
        fi
        exit $exit_code
    fi
}

# Run with quiet option
run_with_quiet() {
    local description="$1"
    local command="$2"

    if [ "$VERBOSE" = "1" ]; then
        echo "🔄 $description"
        eval "$command"
    else
        eval "$command" > /dev/null 2>&1
    fi

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✅${NC} $description"
    else
        echo -e "${RED}❌${NC} $description"
        exit 1
    fi
}

# Run tests and extract count
run_silent_with_test_count() {
    local description="$1"
    local command="$2"
    local test_type="$3"

    if [ "$VERBOSE" = "1" ]; then
        echo "🔄 Running $test_type tests..."
        eval "$command"
        local exit_code=$?
    else
        output=$(eval "$command" 2>&1)
        local exit_code=$?

        # Extract test count from output
        if [ "$test_type" = "rspec" ]; then
            test_count=$(echo "$output" | grep -E '[0-9]+ examples?' | tail -1 | grep -oE '[0-9]+ examples?')
        elif [ "$test_type" = "pytest" ]; then
            test_count=$(echo "$output" | grep -E 'passed|failed' | tail -1)
        elif [ "$test_type" = "jest" ]; then
            test_count=$(echo "$output" | grep -E 'Tests:' | tail -1)
        fi
    fi

    if [ $exit_code -eq 0 ]; then
        if [ -n "$test_count" ]; then
            echo -e "${GREEN}✅${NC} $description ($test_count)"
        else
            echo -e "${GREEN}✅${NC} $description"
        fi
    else
        echo -e "${RED}❌${NC} $description"
        if [ "$VERBOSE" != "1" ] && [ -n "$output" ]; then
            echo "$output"
        fi
        exit $exit_code
    fi
}