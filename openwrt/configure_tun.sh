#!/bin/bash
# TUN 由 sing-box auto_redirect 与 fw4 协同管理。
exec bash "$(dirname "$0")/apply_subscription.sh" network
