#!/bin/bash
echo '由新模板决定模式，确认应用前不会停服。TProxy 请先启用配套服务。'
exec bash "$(dirname "$0")/apply_subscription.sh" setup
