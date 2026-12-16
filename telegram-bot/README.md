# DiscYou Telegram AI assistant

A Telegram bot that answers only questions about the DiscYou project.

## 1. Create the Telegram bot
1. Open Telegram and search for the verified account @BotFather.
2. Send /newbot and follow its instructions.
3. Choose a display name and username (the username must end in bot).
4. Copy the token privately. Never post it in a chat or commit it to GitHub.

## 2. Get an OpenAI API key
Create an API key in the OpenAI Platform. API usage is billed separately from a ChatGPT subscription. Keep the key private.

## 3. Deploy on Render
1. Sign in to Render and choose New -> Blueprint.
2. Connect the Artm4ikk/DisYou GitHub repository.
3. Select the repository's render.yaml (service root is telegram-bot).
4. In the service Environment settings, add TELEGRAM_BOT_TOKEN and OPENAI_API_KEY.
5. Deploy. The worker starts polling Telegram.

The bot uses environment variables only; do not put secrets in source code.

## Local run
Python 3.10+:
```bash
cd telegram-bot
python -m venv .venv
# Activate the virtual environment, then:
pip install -r requirements.txt
export TELEGRAM_BOT_TOKEN="..."
export OPENAI_API_KEY="..."
python bot.py
```

On Windows PowerShell use:
```powershell
$env:TELEGRAM_BOT_TOKEN="..."
$env:OPENAI_API_KEY="..."
python bot.py
```

## Scope and limitations
The assistant has a strict DiscYou-only system instruction and a project knowledge file. It cannot change the app, deploy APKs, or inspect live project status. Update knowledge.md when verified project facts change. The OpenAI API key is separate from ChatGPT Plus/Free access and API usage may incur charges.
