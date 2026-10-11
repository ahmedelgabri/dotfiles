/**
 * History hooks from atuinsh/atuin@c25713e9ec79.
 * The Hub and desktop hooks require the ai feature, which our build omits.
 *
 * MIT License
 *
 * Copyright (c) 2026 Atuin, Inc.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */
import type {ExtensionAPI} from '@earendil-works/pi-coding-agent'

const ATUIN_AUTHOR = 'pi'
const ATUIN = 'atuin'
const ATUIN_TIMEOUT_MS = 10_000

async function startHistory(
	pi: ExtensionAPI,
	cwd: string,
	command: string,
	sessionId: string,
): Promise<string | undefined> {
	try {
		// pi.exec has no env option. Keep the Pi session separate from its parent shell.
		const result = await pi.exec(
			'env',
			[
				`ATUIN_SESSION=${sessionId}`,
				ATUIN,
				'history',
				'start',
				'--author',
				ATUIN_AUTHOR,
				'--author-kind',
				'agent',
				'--',
				command,
			],
			{cwd, timeout: ATUIN_TIMEOUT_MS},
		)

		if (result.code !== 0) return undefined

		const id = result.stdout.trim()
		return id.length > 0 ? id : undefined
	} catch {
		return undefined
	}
}

async function endHistory(
	pi: ExtensionAPI,
	cwd: string,
	historyId: string,
	exitCode: number,
): Promise<void> {
	try {
		await pi.exec(
			ATUIN,
			['history', 'end', historyId, '--exit', String(exitCode)],
			{cwd, timeout: ATUIN_TIMEOUT_MS},
		)
	} catch {
		// Ignore Atuin failures so command execution is never blocked.
	}
}

// pi's bash tool reports failures by appending a status line to the result
// text rather than exposing a numeric exit code, so recover it from there.
// omp's keeps them in its details too, and brackets the status lines.
export function exitCodeFromResult(result: unknown, isError: boolean): number {
	if (!isError) return 0

	const details = (
		result as {details?: {exitCode?: unknown; timedOut?: unknown}} | undefined
	)?.details
	if (details?.timedOut === true) return 124
	if (typeof details?.exitCode === 'number') return details.exitCode

	const content = (result as {content?: unknown} | undefined)?.content
	const text = Array.isArray(content)
		? content
				.map((part) => {
					const t = (part as {text?: unknown} | undefined)?.text
					return typeof t === 'string' ? t : ''
				})
				.join('\n')
		: ''

	const exited = text.match(/Command exited with code (\d+)\s*$/)
	if (exited) return Number(exited[1])
	if (
		/Command aborted\]?\s*$/.test(text) ||
		text.startsWith('[Command cancelled]')
	)
		return 130
	if (/Command timed out( after \S+ seconds)?\]?\s*$/.test(text)) return 124
	return 1
}

export default function atuinPiExtension(pi: ExtensionAPI) {
	// Atuin history IDs for in-flight bash tool calls, keyed by tool call ID.
	const pending = new Map<string, string>()

	// Observe bash executions through events instead of registering a bash
	// tool: registering one conflicts with other extensions that provide
	// their own bash tool (sandboxes, RTK, remote runners), while events
	// fire no matter which extension's bash tool ends up executing the
	// command.
	pi.on('tool_call', async (event, ctx) => {
		if (event.toolName !== 'bash') return

		const command = (event.input as {command?: unknown}).command
		if (typeof command !== 'string' || command.length === 0) return

		const historyId = await startHistory(
			pi,
			ctx.cwd,
			command,
			ctx.sessionManager.getSessionId(),
		)
		if (historyId) pending.set(event.toolCallId, historyId)
	})

	// tool_execution_end also fires when another extension blocks the call,
	// unlike tool_result, so entries started above are always closed.
	pi.on('tool_execution_end', async (event, ctx) => {
		const historyId = pending.get(event.toolCallId)
		if (!historyId) return
		pending.delete(event.toolCallId)

		await endHistory(
			pi,
			ctx.cwd,
			historyId,
			exitCodeFromResult(event.result, event.isError),
		)
	})
}
