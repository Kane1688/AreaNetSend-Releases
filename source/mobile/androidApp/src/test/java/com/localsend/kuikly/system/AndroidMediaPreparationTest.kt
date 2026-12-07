package com.localsend.kuikly.system

import org.junit.Assert.*
import org.junit.Test
import java.nio.file.Files

class AndroidMediaPreparationTest {
    @Test fun cancellationWaitsForWorkerToCloseItsStreamBeforeRollingBack() {
        val copy = Files.createTempFile("media-owned-", ".tmp").toFile()
        try {
            val task = AndroidMediaPreparation()
            task.own(copy)
            task.cancel()
            assertTrue(copy.exists())
            assertFalse(task.complete())
            assertFalse(copy.exists())
        } finally { copy.delete() }
    }

    @Test fun completedButUnacceptedResultStillRollsBackOnClose() {
        val copy = Files.createTempFile("media-unaccepted-", ".tmp").toFile()
        try {
            val task = AndroidMediaPreparation()
            task.own(copy)
            assertTrue(task.complete())
            task.cancel()
            assertFalse(copy.exists())
            assertFalse(task.commit())
        } finally { copy.delete() }
    }

    @Test fun sharedCommitReleasesOwnershipAndPreservesTheOriginalFile() {
        val copy = Files.createTempFile("media-accepted-", ".tmp").toFile()
        val original = Files.createTempFile("media-source-", ".tmp").toFile()
        try {
            val task = AndroidMediaPreparation()
            task.own(copy)
            assertTrue(task.complete())
            assertTrue(task.commit())
            task.cancel()
            assertTrue(copy.exists())
            assertTrue(original.exists())
        } finally { copy.delete(); original.delete() }
    }
}
