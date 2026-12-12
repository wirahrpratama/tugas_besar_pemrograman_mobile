import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  arrayUnion,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
} from 'firebase/firestore';

const __dirname = dirname(fileURLToPath(import.meta.url));
const rulesPath = resolve(__dirname, '../../firestore.rules');
const projectId = 'sifasilitas-rules-test';

const TEST_USERS = {
  pelapor1: {
    uid: 'pelapor_1',
    nama: 'Aldi Pelapor',
    identity_number: '241402001',
    email: 'aldi@students.usu.ac.id',
    sub_role: 'mahasiswa',
    role: 'pelapor',
  },
  pelapor2: {
    uid: 'pelapor_2',
    nama: 'Bima Pelapor',
    identity_number: '241402002',
    email: 'bima@students.usu.ac.id',
    sub_role: 'mahasiswa',
    role: 'pelapor',
  },
  unverified: {
    uid: 'pelapor_unverified',
    nama: 'Citra Belum Verifikasi',
    identity_number: '241402003',
    email: 'citra@students.usu.ac.id',
    sub_role: 'mahasiswa',
    role: 'pelapor',
  },
  teknisi1: {
    uid: 'teknisi_1',
    nama: 'Budi Teknisi',
    identity_number: '199001012020011001',
    email: 'budi@usu.ac.id',
    sub_role: 'teknisi',
    role: 'teknisi',
  },
  teknisi2: {
    uid: 'teknisi_2',
    nama: 'Dedi Teknisi',
    identity_number: '199001012020011002',
    email: 'dedi@usu.ac.id',
    sub_role: 'teknisi',
    role: 'teknisi',
  },
  admin1: {
    uid: 'admin_1',
    nama: 'Admin Kampus',
    identity_number: '198501012010011001',
    email: 'admin@usu.ac.id',
    sub_role: 'admin',
    role: 'admin',
  },
};

function buildBaseReport({
  reporterUid = TEST_USERS.pelapor1.uid,
  reporterName = TEST_USERS.pelapor1.nama,
  status = 'reported',
  assignedTeknisiUid = null,
  assignedTeknisiNama = null,
  supporterUids = [reporterUid],
  fotoSesudahUrl = null,
  confirmedByReporter = false,
} = {}) {
  const now = Timestamp.fromMillis(Date.now() - 60_000);
  const deadline = Timestamp.fromMillis(Date.now() + 6 * 3600_000);
  const base = {
    ticket_number: 'TKT-20261212-rep001',
    reporter_uid: reporterUid,
    reporter_name: reporterName,
    reporter_sub_role: 'mahasiswa',
    location_id: 'loc_r101',
    kode_ruangan: 'QR-GDA-101',
    nama_gedung: 'Gedung A',
    nama_ruangan: 'Ruang 101',
    category_id: 'cat_ac',
    nama_objek: 'AC Ruangan',
    prioritas: 'tinggi',
    prioritas_rank: 2,
    target_sla_jam: 6,
    deskripsi: 'AC mati total dan mengeluarkan suara berisik saat dinyalakan.',
    foto_sebelum_url: 'photo:photo_before_1',
    foto_sesudah_url: fotoSesudahUrl,
    status,
    assigned_teknisi_uid: assignedTeknisiUid,
    assigned_teknisi_nama: assignedTeknisiNama,
    upvotes_count: supporterUids.length,
    supporter_uids: supporterUids,
    confirmed_by_reporter: confirmedByReporter,
    created_at: now,
    sla_deadline: deadline,
    updated_at: now,
  };
  if (status === 'resolved') {
    base.resolved_at = now;
  }
  if (status === 'cancelled') {
    base.cancelled_at = now;
  }
  return base;
}

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    rules: readFileSync(rulesPath, 'utf8'),
    host: '127.0.0.1',
    port: 8080,
  },
});

async function seedBaseline({ withUnverifiedUser = true } = {}) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = Timestamp.fromMillis(Date.now() - 120_000);
    for (const u of Object.values(TEST_USERS)) {
      if (!withUnverifiedUser && u.uid === TEST_USERS.unverified.uid) {
        continue;
      }
      await setDoc(doc(db, 'users', u.uid), {
        nama: u.nama,
        identity_number: u.identity_number,
        email: u.email,
        sub_role: u.sub_role,
        role: u.role,
        created_at: now,
      });
    }
    await setDoc(doc(db, 'locations', 'loc_r101'), {
      kode_ruangan: 'QR-GDA-101',
      nama_gedung: 'Gedung A',
      nama_ruangan: 'Ruang 101',
      lantai: 1,
      created_at: now,
    });
    await setDoc(doc(db, 'categories', 'cat_ac'), {
      nama_objek: 'AC Ruangan',
      prioritas_default: 'tinggi',
      target_sla_jam: 6,
      created_at: now,
    });
  });
}

function dbFor(user, { emailVerified = true } = {}) {
  return testEnv
    .authenticatedContext(user.uid, {
      email: user.email,
      email_verified: emailVerified,
    })
    .firestore();
}

test.beforeEach(async () => {
  await testEnv.clearFirestore();
  await seedBaseline();
});

test.after(async () => {
  await testEnv.cleanup();
});

test('Unverified pelapor can create/read own users doc but cannot access operational collections', async () => {
  await testEnv.clearFirestore();
  await seedBaseline({ withUnverifiedUser: false });

  const unverifiedDb = dbFor(TEST_USERS.unverified, { emailVerified: false });

  await assertSucceeds(
    setDoc(doc(unverifiedDb, 'users', TEST_USERS.unverified.uid), {
      nama: TEST_USERS.unverified.nama,
      identity_number: TEST_USERS.unverified.identity_number,
      email: TEST_USERS.unverified.email,
      sub_role: 'mahasiswa',
      role: 'pelapor',
      created_at: serverTimestamp(),
    }),
  );

  await assertSucceeds(getDoc(doc(unverifiedDb, 'users', TEST_USERS.unverified.uid)));
  await assertFails(getDoc(doc(unverifiedDb, 'locations', 'loc_r101')));
  await assertFails(getDoc(doc(unverifiedDb, 'categories', 'cat_ac')));
  await assertFails(
    setDoc(doc(unverifiedDb, 'report_photos', 'p_unverified'), {
      data_base64: 'AQID',
      mime_type: 'image/jpeg',
      owner_uid: TEST_USERS.unverified.uid,
      scope: 'report',
      created_at: serverTimestamp(),
    }),
  );
  await assertFails(
    getDocs(
      query(
        collection(unverifiedDb, 'reports'),
        where('location_id', '==', 'loc_r101'),
        where('status', 'in', ['reported', 'verified', 'assigned', 'in_progress']),
      ),
    ),
  );
});

test('Pelapor cannot escalate role/sub_role or mutate identity_number on users/{uid}', async () => {
  const pelaporDb = dbFor(TEST_USERS.pelapor1);

  await assertFails(
    updateDoc(doc(pelaporDb, 'users', TEST_USERS.pelapor1.uid), {
      role: 'admin',
    }),
  );
  await assertFails(
    updateDoc(doc(pelaporDb, 'users', TEST_USERS.pelapor1.uid), {
      sub_role: 'admin',
    }),
  );
  await assertFails(
    updateDoc(doc(pelaporDb, 'users', TEST_USERS.pelapor1.uid), {
      identity_number: '999999999',
    }),
  );
  await assertSucceeds(
    updateDoc(doc(pelaporDb, 'users', TEST_USERS.pelapor1.uid), {
      nama: 'Aldi Diperbarui',
    }),
  );
});

test('report_photos blocks list, protects chat photos by report access, and validates payload size & extra fields', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = Timestamp.fromMillis(Date.now() - 30_000);
    await setDoc(
      doc(db, 'reports', 'rep_chat'),
      buildBaseReport({ reporterUid: TEST_USERS.pelapor1.uid }),
    );
    await setDoc(doc(db, 'report_photos', 'chat_photo_1'), {
      data_base64: 'AQIDBA==',
      mime_type: 'image/jpeg',
      owner_uid: TEST_USERS.pelapor1.uid,
      scope: 'chat',
      report_id: 'rep_chat',
      created_at: now,
    });
    await setDoc(doc(db, 'report_photos', 'public_report_photo'), {
      data_base64: 'AQIDBA==',
      mime_type: 'image/jpeg',
      owner_uid: TEST_USERS.pelapor1.uid,
      scope: 'report',
      created_at: now,
    });
  });

  const pelapor1Db = dbFor(TEST_USERS.pelapor1);
  const pelapor2Db = dbFor(TEST_USERS.pelapor2);
  const adminDb = dbFor(TEST_USERS.admin1);

  // List disabled for everyone including Admin
  await assertFails(getDocs(collection(adminDb, 'report_photos')));
  await assertFails(getDocs(collection(pelapor1Db, 'report_photos')));

  // Chat photo allowed for reporter & admin, denied for unrelated pelapor2
  await assertSucceeds(getDoc(doc(pelapor1Db, 'report_photos', 'chat_photo_1')));
  await assertSucceeds(getDoc(doc(adminDb, 'report_photos', 'chat_photo_1')));
  await assertFails(getDoc(doc(pelapor2Db, 'report_photos', 'chat_photo_1')));

  // Standard report photo readable by verified users
  await assertSucceeds(getDoc(doc(pelapor2Db, 'report_photos', 'public_report_photo')));

  // Oversized base64 & unexpected field rejected
  await assertFails(
    setDoc(doc(pelapor1Db, 'report_photos', 'too_big'), {
      data_base64: 'a'.repeat(275001),
      mime_type: 'image/jpeg',
      owner_uid: TEST_USERS.pelapor1.uid,
      scope: 'report',
      created_at: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(pelapor1Db, 'report_photos', 'extra_field'), {
      data_base64: 'AQID',
      mime_type: 'image/jpeg',
      owner_uid: TEST_USERS.pelapor1.uid,
      scope: 'report',
      created_at: serverTimestamp(),
      evil_field: true,
    }),
  );
});

test('reports atomic creation succeeds with lock+supporter+log and rejects missing lock', async () => {
  const pelaporDb = dbFor(TEST_USERS.pelapor1);

  // Direct create without active_tickets lock must fail
  await assertFails(
    setDoc(doc(pelaporDb, 'reports', 'rep_no_lock'), {
      ...buildBaseReport(),
      created_at: serverTimestamp(),
      updated_at: serverTimestamp(),
    }),
  );

  // Full atomic transaction create must succeed
  await assertSucceeds(
    runTransaction(pelaporDb, async (tx) => {
      const reportRef = doc(pelaporDb, 'reports', 'rep_tx_1');
      const lockRef = doc(pelaporDb, 'active_tickets', 'loc_r101_cat_ac');
      const supRef = doc(
        pelaporDb,
        'reports',
        'rep_tx_1',
        'supporters',
        TEST_USERS.pelapor1.uid,
      );
      const logRef = doc(pelaporDb, 'reports', 'rep_tx_1', 'logs', 'log_init');

      tx.set(lockRef, {
        report_id: 'rep_tx_1',
        location_id: 'loc_r101',
        category_id: 'cat_ac',
        created_at: serverTimestamp(),
      });
      tx.set(reportRef, {
        ...buildBaseReport(),
        created_at: serverTimestamp(),
        updated_at: serverTimestamp(),
      });
      tx.set(supRef, {
        user_uid: TEST_USERS.pelapor1.uid,
        nama: TEST_USERS.pelapor1.nama,
        created_at: serverTimestamp(),
      });
      tx.set(logRef, {
        actor_uid: TEST_USERS.pelapor1.uid,
        actor_nama: TEST_USERS.pelapor1.nama,
        actor_role: 'pelapor',
        status_lama: null,
        status_baru: 'reported',
        catatan: 'Laporan kerusakan baru dibuat.',
        created_at: serverTimestamp(),
      });
    }),
  );

  // Server-filtered active reports query matches rules
  const activeSnap = await assertSucceeds(
    getDocs(
      query(
        collection(dbFor(TEST_USERS.pelapor2), 'reports'),
        where('location_id', '==', 'loc_r101'),
        where('status', 'in', ['reported', 'verified', 'assigned', 'in_progress']),
      ),
    ),
  );
  if (activeSnap.size !== 1) {
    throw new Error(`Expected 1 active report, got ${activeSnap.size}`);
  }
});

test('reports enforces read privacy for terminal tickets, blocks illegal status transitions, and restricts subcollections', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = Timestamp.fromMillis(Date.now() - 30_000);
    await setDoc(
      doc(db, 'reports', 'rep_active'),
      buildBaseReport({
        reporterUid: TEST_USERS.pelapor1.uid,
        status: 'reported',
      }),
    );
    await setDoc(doc(db, 'reports', 'rep_active', 'supporters', TEST_USERS.pelapor1.uid), {
      user_uid: TEST_USERS.pelapor1.uid,
      nama: TEST_USERS.pelapor1.nama,
      created_at: now,
    });
    await setDoc(doc(db, 'reports', 'rep_active', 'logs', 'l1'), {
      actor_uid: TEST_USERS.pelapor1.uid,
      actor_nama: TEST_USERS.pelapor1.nama,
      actor_role: 'pelapor',
      status_lama: null,
      status_baru: 'reported',
      catatan: 'Dibuat.',
      created_at: now,
    });

    await setDoc(
      doc(db, 'reports', 'rep_resolved'),
      buildBaseReport({
        reporterUid: TEST_USERS.pelapor1.uid,
        status: 'resolved',
        assignedTeknisiUid: TEST_USERS.teknisi1.uid,
        assignedTeknisiNama: TEST_USERS.teknisi1.nama,
        fotoSesudahUrl: 'photo:after_1',
        confirmedByReporter: true,
      }),
    );
    await setDoc(
      doc(db, 'reports', 'rep_rejected'),
      buildBaseReport({
        reporterUid: TEST_USERS.pelapor1.uid,
        status: 'rejected',
      }),
    );
  });

  const pelapor1Db = dbFor(TEST_USERS.pelapor1);
  const pelapor2Db = dbFor(TEST_USERS.pelapor2);
  const teknisi1Db = dbFor(TEST_USERS.teknisi1);
  const teknisi2Db = dbFor(TEST_USERS.teknisi2);
  const adminDb = dbFor(TEST_USERS.admin1);

  // Active ticket readable by pelapor2; terminal tickets denied to unrelated pelapor2
  await assertSucceeds(getDoc(doc(pelapor2Db, 'reports', 'rep_active')));
  await assertFails(getDoc(doc(pelapor2Db, 'reports', 'rep_resolved')));
  await assertFails(getDoc(doc(pelapor2Db, 'reports', 'rep_rejected')));
  await assertSucceeds(getDoc(doc(pelapor1Db, 'reports', 'rep_resolved')));

  // Subcollections logs & supporters protected from outside pelapor2
  await assertFails(
    getDoc(doc(pelapor2Db, 'reports', 'rep_active', 'logs', 'l1')),
  );
  await assertFails(
    getDoc(
      doc(
        pelapor2Db,
        'reports',
        'rep_active',
        'supporters',
        TEST_USERS.pelapor1.uid,
      ),
    ),
  );
  await assertSucceeds(
    getDoc(doc(pelapor1Db, 'reports', 'rep_active', 'logs', 'l1')),
  );
  await assertSucceeds(
    getDoc(
      doc(
        pelapor1Db,
        'reports',
        'rep_active',
        'supporters',
        TEST_USERS.pelapor1.uid,
      ),
    ),
  );

  // Supporter cannot be added to a resolved ticket
  await assertFails(
    runTransaction(pelapor2Db, async (tx) => {
      tx.update(doc(pelapor2Db, 'reports', 'rep_resolved'), {
        upvotes_count: increment(1),
        supporter_uids: arrayUnion(TEST_USERS.pelapor2.uid),
        updated_at: serverTimestamp(),
      });
      tx.set(
        doc(
          pelapor2Db,
          'reports',
          'rep_resolved',
          'supporters',
          TEST_USERS.pelapor2.uid,
        ),
        {
          user_uid: TEST_USERS.pelapor2.uid,
          nama: TEST_USERS.pelapor2.nama,
          created_at: serverTimestamp(),
        },
      );
    }),
  );

  // Pelapor cannot manipulate status directly (reported -> verified)
  await assertFails(
    updateDoc(doc(pelapor1Db, 'reports', 'rep_active'), {
      status: 'verified',
      updated_at: serverTimestamp(),
    }),
  );

  // Admin cannot skip reported -> resolved
  await assertFails(
    updateDoc(doc(adminDb, 'reports', 'rep_active'), {
      status: 'resolved',
      foto_sesudah_url: 'photo:after_2',
      resolved_at: serverTimestamp(),
      updated_at: serverTimestamp(),
    }),
  );

  // Admin cannot reject with empty log catatan
  await assertFails(
    runTransaction(adminDb, async (tx) => {
      tx.update(doc(adminDb, 'reports', 'rep_active'), {
        status: 'rejected',
        updated_at: serverTimestamp(),
      });
      tx.set(doc(adminDb, 'reports', 'rep_active', 'logs', 'log_rej'), {
        actor_uid: TEST_USERS.admin1.uid,
        actor_nama: TEST_USERS.admin1.nama,
        actor_role: 'admin',
        status_lama: 'reported',
        status_baru: 'rejected',
        catatan: '',
        created_at: serverTimestamp(),
      });
    }),
  );

  // Teknisi cannot verify or reassign ticket, and unassigned teknisi2 cannot start progress
  await assertFails(
    updateDoc(doc(teknisi1Db, 'reports', 'rep_active'), {
      status: 'verified',
      updated_at: serverTimestamp(),
    }),
  );
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(
      doc(ctx.firestore(), 'reports', 'rep_assigned'),
      buildBaseReport({
        reporterUid: TEST_USERS.pelapor1.uid,
        status: 'assigned',
        assignedTeknisiUid: TEST_USERS.teknisi1.uid,
        assignedTeknisiNama: TEST_USERS.teknisi1.nama,
      }),
    );
  });
  await assertFails(
    updateDoc(doc(teknisi2Db, 'reports', 'rep_assigned'), {
      status: 'in_progress',
      updated_at: serverTimestamp(),
    }),
  );
});

test('reports full valid lifecycle (upvote, verify, assign, start, resolve, reject confirmation, re-resolve, confirm, cancel) succeeds below rule limits', async () => {
  const pelapor1Db = dbFor(TEST_USERS.pelapor1);
  const pelapor2Db = dbFor(TEST_USERS.pelapor2);
  const adminDb = dbFor(TEST_USERS.admin1);
  const teknisi1Db = dbFor(TEST_USERS.teknisi1);

  // 1. Create ticket rep_life_1
  await assertSucceeds(
    runTransaction(pelapor1Db, async (tx) => {
      tx.set(doc(pelapor1Db, 'active_tickets', 'loc_r101_cat_ac'), {
        report_id: 'rep_life_1',
        location_id: 'loc_r101',
        category_id: 'cat_ac',
        created_at: serverTimestamp(),
      });
      tx.set(doc(pelapor1Db, 'reports', 'rep_life_1'), {
        ...buildBaseReport(),
        created_at: serverTimestamp(),
        updated_at: serverTimestamp(),
      });
      tx.set(
        doc(pelapor1Db, 'reports', 'rep_life_1', 'supporters', TEST_USERS.pelapor1.uid),
        {
          user_uid: TEST_USERS.pelapor1.uid,
          nama: TEST_USERS.pelapor1.nama,
          created_at: serverTimestamp(),
        },
      );
      tx.set(doc(pelapor1Db, 'reports', 'rep_life_1', 'logs', 'l0'), {
        actor_uid: TEST_USERS.pelapor1.uid,
        actor_nama: TEST_USERS.pelapor1.nama,
        actor_role: 'pelapor',
        status_lama: null,
        status_baru: 'reported',
        catatan: 'Laporan awal dibuat.',
        created_at: serverTimestamp(),
      });
    }),
  );

  // 2. Pelapor 2 upvotes
  await assertSucceeds(
    runTransaction(pelapor2Db, async (tx) => {
      tx.set(
        doc(pelapor2Db, 'reports', 'rep_life_1', 'supporters', TEST_USERS.pelapor2.uid),
        {
          user_uid: TEST_USERS.pelapor2.uid,
          nama: TEST_USERS.pelapor2.nama,
          created_at: serverTimestamp(),
        },
      );
      tx.update(doc(pelapor2Db, 'reports', 'rep_life_1'), {
        upvotes_count: increment(1),
        supporter_uids: arrayUnion(TEST_USERS.pelapor2.uid),
        updated_at: serverTimestamp(),
      });
    }),
  );

  // 3. Admin verifies -> assigns teknisi1
  await assertSucceeds(
    runTransaction(adminDb, async (tx) => {
      tx.update(doc(adminDb, 'reports', 'rep_life_1'), {
        status: 'verified',
        updated_at: serverTimestamp(),
      });
      tx.set(doc(adminDb, 'reports', 'rep_life_1', 'logs', 'l1'), {
        actor_uid: TEST_USERS.admin1.uid,
        actor_nama: TEST_USERS.admin1.nama,
        actor_role: 'admin',
        status_lama: 'reported',
        status_baru: 'verified',
        catatan: 'Laporan valid.',
        created_at: serverTimestamp(),
      });
    }),
  );
  await assertSucceeds(
    runTransaction(adminDb, async (tx) => {
      tx.update(doc(adminDb, 'reports', 'rep_life_1'), {
        status: 'assigned',
        assigned_teknisi_uid: TEST_USERS.teknisi1.uid,
        assigned_teknisi_nama: TEST_USERS.teknisi1.nama,
        updated_at: serverTimestamp(),
      });
      tx.set(doc(adminDb, 'reports', 'rep_life_1', 'logs', 'l2'), {
        actor_uid: TEST_USERS.admin1.uid,
        actor_nama: TEST_USERS.admin1.nama,
        actor_role: 'admin',
        status_lama: 'verified',
        status_baru: 'assigned',
        catatan: 'Ditugaskan ke Budi.',
        created_at: serverTimestamp(),
      });
    }),
  );

  // 4. Teknisi1 starts -> resolves -> pelapor1 rejects confirmation -> teknisi1 resolves again -> pelapor1 confirms
  await assertSucceeds(
    runTransaction(teknisi1Db, async (tx) => {
      tx.update(doc(teknisi1Db, 'reports', 'rep_life_1'), {
        status: 'in_progress',
        updated_at: serverTimestamp(),
      });
      tx.set(doc(teknisi1Db, 'reports', 'rep_life_1', 'logs', 'l3'), {
        actor_uid: TEST_USERS.teknisi1.uid,
        actor_nama: TEST_USERS.teknisi1.nama,
        actor_role: 'teknisi',
        status_lama: 'assigned',
        status_baru: 'in_progress',
        catatan: 'Sedang dikerjakan.',
        created_at: serverTimestamp(),
      });
    }),
  );
  await assertSucceeds(
    runTransaction(teknisi1Db, async (tx) => {
      tx.update(doc(teknisi1Db, 'reports', 'rep_life_1'), {
        status: 'resolved',
        foto_sesudah_url: 'photo:after_ok',
        resolved_at: serverTimestamp(),
        updated_at: serverTimestamp(),
      });
      tx.delete(doc(teknisi1Db, 'active_tickets', 'loc_r101_cat_ac'));
      tx.set(doc(teknisi1Db, 'reports', 'rep_life_1', 'logs', 'l4'), {
        actor_uid: TEST_USERS.teknisi1.uid,
        actor_nama: TEST_USERS.teknisi1.nama,
        actor_role: 'teknisi',
        status_lama: 'in_progress',
        status_baru: 'resolved',
        catatan: 'Sudah diperbaiki.',
        created_at: serverTimestamp(),
      });
    }),
  );
  await assertSucceeds(
    runTransaction(pelapor1Db, async (tx) => {
      tx.update(doc(pelapor1Db, 'reports', 'rep_life_1'), {
        status: 'in_progress',
        confirmed_by_reporter: false,
        updated_at: serverTimestamp(),
      });
      tx.set(doc(pelapor1Db, 'active_tickets', 'loc_r101_cat_ac'), {
        report_id: 'rep_life_1',
        location_id: 'loc_r101',
        category_id: 'cat_ac',
        created_at: serverTimestamp(),
      });
      tx.set(doc(pelapor1Db, 'reports', 'rep_life_1', 'logs', 'l5'), {
        actor_uid: TEST_USERS.pelapor1.uid,
        actor_nama: TEST_USERS.pelapor1.nama,
        actor_role: 'pelapor',
        status_lama: 'resolved',
        status_baru: 'in_progress',
        catatan: 'Masih sedikit berisik.',
        created_at: serverTimestamp(),
      });
    }),
  );
  await assertSucceeds(
    runTransaction(teknisi1Db, async (tx) => {
      tx.update(doc(teknisi1Db, 'reports', 'rep_life_1'), {
        status: 'resolved',
        foto_sesudah_url: 'photo:after_ok_2',
        resolved_at: serverTimestamp(),
        updated_at: serverTimestamp(),
      });
      tx.delete(doc(teknisi1Db, 'active_tickets', 'loc_r101_cat_ac'));
      tx.set(doc(teknisi1Db, 'reports', 'rep_life_1', 'logs', 'l6'), {
        actor_uid: TEST_USERS.teknisi1.uid,
        actor_nama: TEST_USERS.teknisi1.nama,
        actor_role: 'teknisi',
        status_lama: 'in_progress',
        status_baru: 'resolved',
        catatan: 'Baut dikencangkan.',
        created_at: serverTimestamp(),
      });
    }),
  );
  await assertSucceeds(
    runTransaction(pelapor1Db, async (tx) => {
      tx.update(doc(pelapor1Db, 'reports', 'rep_life_1'), {
        confirmed_by_reporter: true,
        updated_at: serverTimestamp(),
      });
      tx.set(doc(pelapor1Db, 'reports', 'rep_life_1', 'logs', 'l7'), {
        actor_uid: TEST_USERS.pelapor1.uid,
        actor_nama: TEST_USERS.pelapor1.nama,
        actor_role: 'pelapor',
        status_lama: 'resolved',
        status_baru: 'resolved',
        catatan: 'Sudah dingin kembali.',
        created_at: serverTimestamp(),
      });
    }),
  );

  // 5. Pelapor 1 creates rep_cancel_1 and cancels before verification
  await assertSucceeds(
    runTransaction(pelapor1Db, async (tx) => {
      tx.set(doc(pelapor1Db, 'active_tickets', 'loc_r101_cat_ac'), {
        report_id: 'rep_cancel_1',
        location_id: 'loc_r101',
        category_id: 'cat_ac',
        created_at: serverTimestamp(),
      });
      tx.set(doc(pelapor1Db, 'reports', 'rep_cancel_1'), {
        ...buildBaseReport(),
        created_at: serverTimestamp(),
        updated_at: serverTimestamp(),
      });
      tx.set(
        doc(pelapor1Db, 'reports', 'rep_cancel_1', 'supporters', TEST_USERS.pelapor1.uid),
        {
          user_uid: TEST_USERS.pelapor1.uid,
          nama: TEST_USERS.pelapor1.nama,
          created_at: serverTimestamp(),
        },
      );
      tx.set(doc(pelapor1Db, 'reports', 'rep_cancel_1', 'logs', 'lc0'), {
        actor_uid: TEST_USERS.pelapor1.uid,
        actor_nama: TEST_USERS.pelapor1.nama,
        actor_role: 'pelapor',
        status_lama: null,
        status_baru: 'reported',
        catatan: 'Laporan awal dibuat.',
        created_at: serverTimestamp(),
      });
    }),
  );
  await assertSucceeds(
    runTransaction(pelapor1Db, async (tx) => {
      tx.update(doc(pelapor1Db, 'reports', 'rep_cancel_1'), {
        status: 'cancelled',
        cancelled_at: serverTimestamp(),
        updated_at: serverTimestamp(),
      });
      tx.delete(doc(pelapor1Db, 'active_tickets', 'loc_r101_cat_ac'));
      tx.set(doc(pelapor1Db, 'reports', 'rep_cancel_1', 'logs', 'lc1'), {
        actor_uid: TEST_USERS.pelapor1.uid,
        actor_nama: TEST_USERS.pelapor1.nama,
        actor_role: 'pelapor',
        status_lama: 'reported',
        status_baru: 'cancelled',
        catatan: 'Salah pilih ruangan.',
        created_at: serverTimestamp(),
      });
    }),
  );
});

