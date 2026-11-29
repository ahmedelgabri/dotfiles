// ==UserScript==
// @name        NixPkgs Info for merged pull requests
// @namespace   https://gabri.me
// @match       https://github.com/NixOS/nixpkgs/*
// @grant       none
// @version     1.0
// @downloadURL http://127.0.0.1:7337/scripts/nixpkgs-merged-pr-info.user.js
// @author      Ahmed El Gabri <ahmed@gabri.me>
// @description Shows merge commit hash and branch propagation status on GitHub PR pages. Compatible with Refined GitHub and GitHub's SPA navigation.
// @run-at      document-idle
// ==/UserScript==

;(function () {
	'use strict'

	/* ──────────────────────────────────────────────────────────────
	 *  CONFIGURATION
	 * ────────────────────────────────────────────────────────────── */

	const REPO = 'NixOS/nixpkgs'

	const TRACKED_BRANCHES = ['staging-next', 'master', 'nixpkgs-unstable']

	/* ──────────────────────────────────────────────────────────────
	 *  CONSTANTS & STYLES
	 * ────────────────────────────────────────────────────────────── */

	const SCRIPT_ID = 'userscript-pr-info'

	const STYLES = `
    .${SCRIPT_ID}-container {
      display: inline-flex;
      align-items: center;
      gap: 6px;
      margin-left: 8px;
      flex-wrap: wrap;
    }
    .${SCRIPT_ID}-badge {
      display: inline-flex;
      align-items: center;
      gap: 3px;
      padding: 1px 8px;
      border-radius: 2em;
      font-size: 12px;
      font-weight: 500;
      line-height: 20px;
      text-decoration: none !important;
      border: 1px solid transparent;
      transition: opacity 0.15s;
    }
    .${SCRIPT_ID}-badge:hover {
      opacity: 0.8;
    }
    .${SCRIPT_ID}-commit {
      color: var(--fgColor-default, #1f2328);
      background: var(--bgColor-neutral-muted, #818b981f);
      font-family: ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, "Liberation Mono", monospace;
    }
    .${SCRIPT_ID}-branch {
      color: var(--fgColor-muted, #636c76);
      background: var(--bgColor-neutral-muted, #818b981f);
    }
    .${SCRIPT_ID}-branch[data-status="propagated"] {
      color: var(--fgColor-success, #1a7f37);
      background: var(--bgColor-success-muted, #dafbe1);
      border-color: var(--borderColor-success-muted, #4ac26b66);
    }
    .${SCRIPT_ID}-branch[data-status="pending"] {
      color: var(--fgColor-attention, #9a6700);
      background: var(--bgColor-attention-muted, #fff8c5);
      border-color: var(--borderColor-attention-muted, #d4a72c66);
    }
    .${SCRIPT_ID}-branch[data-status="error"] {
      color: var(--fgColor-muted, #636c76);
      background: var(--bgColor-neutral-muted, #818b981f);
    }
    .${SCRIPT_ID}-spinner {
      display: inline-block;
      width: 12px;
      height: 12px;
      border: 1.5px solid currentColor;
      border-right-color: transparent;
      border-radius: 50%;
      animation: ${SCRIPT_ID}-spin 0.6s linear infinite;
    }
    @keyframes ${SCRIPT_ID}-spin {
      to { transform: rotate(360deg); }
    }
  `

	/* ──────────────────────────────────────────────────────────────
	 *  UTILITIES
	 * ────────────────────────────────────────────────────────────── */

	/**
	 * Extract the PR number from the current URL.
	 * @returns {string | null}
	 */
	function parsePRNumber() {
		const match = location.pathname.match(/\/pull\/(\d+)/)
		return match ? match[1] : null
	}

	/**
	 * Fetch JSON from the GitHub API.
	 * Runs on github.com so the browser sends session cookies automatically
	 * (authenticated rate limit: 5,000 req/hr).
	 * @param {string} url
	 * @param {AbortSignal} [signal]
	 * @returns {Promise<object>}
	 */
	function githubApiFetch(url, signal) {
		return fetch(url, {
			headers: {
				Accept: 'application/vnd.github+json',
				'X-GitHub-Api-Version': '2022-11-28',
			},
			signal,
		}).then((r) => {
			if (!r.ok) throw new Error(`GitHub API ${r.status}: ${r.statusText}`)
			return r.json()
		})
	}

	/* ──────────────────────────────────────────────────────────────
	 *  DOM HELPERS
	 * ────────────────────────────────────────────────────────────── */

	/**
	 * Inject the stylesheet once.
	 */
	function injectStyles() {
		if (document.getElementById(`${SCRIPT_ID}-styles`)) return
		const style = document.createElement('style')
		style.id = `${SCRIPT_ID}-styles`
		style.textContent = STYLES
		document.head.appendChild(style)
	}

	/**
	 * Wait for an element matching `selector` to appear in the DOM.
	 * Works with Refined GitHub's deferred rendering.
	 * @param {string} selector
	 * @param {number} [timeoutMs=8000]
	 * @param {AbortSignal} [signal]
	 * @returns {Promise<Element>}
	 */
	function waitForElement(selector, timeoutMs = 8000, signal) {
		return new Promise((resolve, reject) => {
			const existing = document.querySelector(selector)
			if (existing) return resolve(existing)

			const observer = new MutationObserver(() => {
				const el = document.querySelector(selector)
				if (el) {
					observer.disconnect()
					clearTimeout(timer)
					resolve(el)
				}
			})

			observer.observe(document.body, {childList: true, subtree: true})

			const timer = setTimeout(() => {
				observer.disconnect()
				reject(new Error(`Timeout waiting for "${selector}"`))
			}, timeoutMs)

			signal?.addEventListener('abort', () => {
				observer.disconnect()
				clearTimeout(timer)
				reject(new DOMException('Aborted', 'AbortError'))
			})
		})
	}

	/**
	 * Create the info container and append it to the PR header meta line.
	 * Finds the header line reliably across GitHub UI variants.
	 * @param {AbortSignal} [signal]
	 * @returns {Promise<HTMLElement>}
	 */
	async function getOrCreateContainer(signal) {
		// GitHub's PR header meta area — try multiple selectors for
		// compatibility with both vanilla GitHub and Refined GitHub.
		const selectors = [
			'[class*="PageHeader-Description"]',
			'.gh-header-meta .flex-auto', // newer layout
			'.gh-header-meta > div:last-child', // classic layout
			'.gh-header-meta', // fallback
		]

		let anchor = null
		for (const sel of selectors) {
			try {
				anchor = await waitForElement(sel, 6000, signal)
				if (anchor) break
			} catch {
				/* try next */
			}
		}

		if (!anchor) throw new Error('Could not find PR header meta element')

		// Remove any previous container (e.g. after SPA navigation)
		anchor.querySelector(`.${SCRIPT_ID}-container`)?.remove()

		const container = document.createElement('span')
		container.className = `${SCRIPT_ID}-container`
		anchor.appendChild(container)
		return container
	}

	/* ──────────────────────────────────────────────────────────────
	 *  CORE LOGIC
	 * ────────────────────────────────────────────────────────────── */

	/**
	 * Main entry: fetch PR data and render the info badges.
	 * @param {AbortSignal} signal — cancelled on navigation away
	 */
	async function run(signal) {
		const prNumber = parsePRNumber()
		if (!prNumber) return

		const prApiUrl = `https://api.github.com/repos/${REPO}/pulls/${prNumber}`

		injectStyles()

		let prData
		try {
			prData = await githubApiFetch(prApiUrl, signal)
		} catch (err) {
			if (err.name === 'AbortError') return
			console.warn(`[${SCRIPT_ID}] Failed to fetch PR data:`, err)
			return
		}

		if (signal.aborted) return

		// For an open PR this is GitHub's test merge, which changes on every
		// push, so only merged PRs get badges.
		if (!prData.merged) return
		const commitHash = prData.merge_commit_sha
		if (!commitHash) return

		const commitShort = commitHash.slice(0, 7)
		const commitUrl = `https://github.com/${REPO}/commit/${commitHash}`

		let container
		try {
			container = await getOrCreateContainer(signal)
		} catch (err) {
			if (err.name === 'AbortError') return
			console.warn(`[${SCRIPT_ID}]`, err.message)
			return
		}

		if (signal.aborted) return
		drawn = true

		// ── Merge commit hash badge ──
		const commitBadge = document.createElement('a')
		commitBadge.href = commitUrl
		commitBadge.className = `${SCRIPT_ID}-badge ${SCRIPT_ID}-commit`
		commitBadge.textContent = commitShort
		commitBadge.title = `Merge commit: ${commitHash}`
		container.appendChild(commitBadge)

		// ── Branch propagation badges ──
		const compareBaseUrl = `https://github.com/${REPO}/compare`
		const compareApiBase = `https://api.github.com/repos/${REPO}/compare/${commitHash}`

		// Create all badges immediately with loading state
		const badgeElements = TRACKED_BRANCHES.map((branchName) => {
			const badge = document.createElement('a')
			badge.href = `${compareBaseUrl}/${commitHash}...${branchName}`
			badge.className = `${SCRIPT_ID}-badge ${SCRIPT_ID}-branch`
			badge.title = `Checking if merge commit is in ${branchName}…`
			badge.dataset.branch = branchName

			const spinner = document.createElement('span')
			spinner.className = `${SCRIPT_ID}-spinner`
			badge.appendChild(spinner)

			const label = document.createElement('span')
			label.textContent = branchName
			badge.appendChild(label)

			container.appendChild(badge)
			return {badge, branchName}
		})

		// Fetch branch statuses concurrently
		await Promise.allSettled(
			badgeElements.map(async ({badge, branchName}) => {
				try {
					// Use high page number to get only the comparison metadata,
					// avoiding transfer of file/commit lists.
					const data = await githubApiFetch(
						`${compareApiBase}...${branchName}?per_page=1&page=99999`,
						signal,
					)

					if (signal.aborted) return

					const propagated =
						data.status === 'ahead' || data.status === 'identical'

					badge.dataset.status = propagated ? 'propagated' : 'pending'
					badge.title = propagated
						? `✓ Merge commit is in ${branchName}`
						: `✗ Merge commit is NOT yet in ${branchName}`

					// Flip compare direction for "pending" to show how far behind
					if (!propagated) {
						badge.href = `${compareBaseUrl}/${branchName}...${commitHash}`
					}

					// Replace spinner with status icon
					const spinner = badge.querySelector(`.${SCRIPT_ID}-spinner`)
					if (spinner) {
						spinner.replaceWith(
							document.createTextNode(propagated ? '✅' : '⏳'),
						)
					}
				} catch (err) {
					if (err.name === 'AbortError') return
					console.warn(`[${SCRIPT_ID}] Error checking ${branchName}:`, err)

					badge.dataset.status = 'error'
					badge.title = `Error checking ${branchName}: ${err.message}`
					const spinner = badge.querySelector(`.${SCRIPT_ID}-spinner`)
					if (spinner) {
						spinner.replaceWith(document.createTextNode('⚠️'))
					}
				}
			}),
		)
	}

	/* ──────────────────────────────────────────────────────────────
	 *  SPA NAVIGATION HANDLING
	 *
	 *  GitHub uses Turbo (formerly Turbolinks/pjax) for SPA
	 *  navigation. The @match rule fires only on hard page loads.
	 *  We detect soft navigations via:
	 *    1. Navigation API (modern browsers)
	 *    2. turbo:load event (GitHub-specific)
	 *    3. popstate fallback
	 * ────────────────────────────────────────────────────────────── */

	let currentAbortController = null
	let currentPR = null
	let running = false
	let drawn = false

	function startRun() {
		const prNumber = parsePRNumber()

		// navigatesuccess, turbo:load and popstate can all fire for one
		// navigation, and each run costs API requests. Run again for the same
		// PR only when a re-render removed badges that an earlier run drew.
		if (
			prNumber &&
			prNumber === currentPR &&
			(running || !drawn || document.querySelector(`.${SCRIPT_ID}-container`))
		) {
			return
		}

		// Abort any in-flight work from a previous navigation
		currentAbortController?.abort()
		currentAbortController = new AbortController()
		currentPR = prNumber
		running = false
		drawn = false

		// Only run on PR pages
		if (!prNumber) return

		const controller = currentAbortController
		running = true
		run(controller.signal)
			.catch((err) => {
				if (err.name !== 'AbortError') {
					console.error(`[${SCRIPT_ID}] Unexpected error:`, err)
				}
			})
			.finally(() => {
				if (controller === currentAbortController) running = false
			})
	}

	// ── Initial run ──
	startRun()

	// ── Detect SPA navigations ──
	// Method 1: Navigation API (Chrome 102+, modern browsers)
	if (typeof navigation !== 'undefined' && navigation.addEventListener) {
		navigation.addEventListener('navigatesuccess', () => startRun())
	}

	// Method 2: GitHub's Turbo events (works with Refined GitHub)
	document.addEventListener('turbo:load', () => startRun())

	// Method 3: Fallback for popstate (back/forward buttons)
	window.addEventListener('popstate', () => startRun())
})()
