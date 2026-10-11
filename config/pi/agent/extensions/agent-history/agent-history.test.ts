import assert from 'node:assert/strict'
import {test} from 'node:test'
import {exitCodeFromResult} from './index.ts'

test('Bash output is only an exit status when Pi reports an error', () => {
	const result = {content: [{text: 'output\nCommand exited with code 23\n'}]}
	assert.equal(exitCodeFromResult(result, false), 0)
	assert.equal(exitCodeFromResult(result, true), 23)
	assert.equal(exitCodeFromResult({content: [{text: 'Command aborted'}]}, true), 130)
	assert.equal(exitCodeFromResult({details: {timedOut: true, exitCode: 1}}, true), 124)
})
