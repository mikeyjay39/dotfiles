#!/usr/bin/env bash
set -Eeuo pipefail

# Contains basic packages needed for my main driver, for wsl, and for inside containers.

 pacman -Syu --noconfirm
 pacman -S --noconfirm \
	 base-devel \
	 git \
	 which

 # yay
if which yay >/dev/null 2>&1; then
	echo yay already installed
else
	pacman -S --needed base-devel git
	git clone https://aur.archlinux.org/yay.git
	cd yay
	makepkg -si
	cd ..
	rm -rf yay
fi

# tree-sitter-cli is needed now for nvim-treesitter
yay -S --noconfirm \
	bind \
	btop \
	chafa \
	curl \
	docker \
	docker-compose \
	fastfetch \
	fontconfig \
	fd \
	fzf \
	git-crypt \
	github-cli \
	jq \
	imagemagick \
	inetutils \
	lazydocker \
	lsof \
	man-db \
	mermaid-cli \
	neovim \
	nvm \
	reflector \
	rg \
	ripgrep \
	starship \
	stow \
	tree-sitter-cli \
	ttf-jetbrains-mono-nerd \
	tmux \
	tmux-plugin-manager \
	unzip \
	wl-clipboard \
	worktrunk \
	xclip \
	zoxide \
	zsh \
	zsh-autosuggestions \
	zsh-completions\
	zsh-syntax-highlighting

# Make view PKGBUILD enabled by default
yay --editmenu --save

git config --global core.editor "nvim"

# reflector setup
source ./update-reflector-fastest.sh
systemctl enable reflector.timer

fc-cache -fv
