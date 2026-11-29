// ==UserScript==
// @name        Redirect nixos.wiki to wiki.nixos.org
// @namespace   https://gabri.me
// @match       https://nixos.wiki/*
// @match       https://www.nixos.wiki/*
// @grant       none
// @run-at      document-start
// @version     1.0
// @downloadURL http://127.0.0.1:7337/scripts/nixos-wiki-redirect.user.js
// @author      Ahmed El Gabri <ahmed@gabri.me>
// @description Sends nixos.wiki pages to the same page on wiki.nixos.org.
// ==/UserScript==

;(function () {
	'use strict'

	location.hostname = 'wiki.nixos.org'
})()
