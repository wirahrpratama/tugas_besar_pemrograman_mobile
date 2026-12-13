import 'package:flutter_test/flutter_test.dart';

import 'package:sifasilitas/utils/validators.dart';

void main() {
  group('Validators.emailKampus', () {
    test('menerima domain kampus USU', () {
      expect(Validators.emailKampus('leondo@students.usu.ac.id'), isNull);
      expect(Validators.emailKampus(' Dosen@USU.ac.id '), isNull);
    });

    test('menolak domain lain atau domain tiruan', () {
      expect(Validators.emailKampus('leondo@gmail.com'), isNotNull);
      expect(Validators.emailKampus('a@fake-usu.ac.id'), isNotNull);
      expect(
        Validators.emailKampus('a@students.usu.ac.id.evil.com'),
        isNotNull,
      );
    });

    test('menolak email kosong atau format salah', () {
      expect(Validators.emailKampus(''), 'Email wajib diisi.');
      expect(
        Validators.emailKampus('bukan-email'),
        'Format email tidak valid.',
      );
    });
  });

  group('Validators.email', () {
    test('menerima email sampai 254 karakter dan menolak > 254 karakter', () {
      const domain = '@usu.ac.id'; // 10 karakter
      final valid254 = '${'a' * (254 - domain.length)}$domain';
      final invalid255 = '${'a' * (255 - domain.length)}$domain';

      expect(valid254.length, 254);
      expect(invalid255.length, 255);
      expect(Validators.email(valid254), isNull);
      expect(Validators.email(invalid255), 'Email maksimal 254 karakter.');
    });

    test('menolak format domain invalid, spasi, dan null', () {
      const invalidEmails = [
        null,
        '',
        '   ',
        'user@...',
        'user@.usu.ac.id',
        'user@usu..ac.id',
        'user@usu.ac.id.',
        'user@-usu.ac.id',
        'user@usu-.ac.id',
        'user@a.b',
        'user name@usu.ac.id',
      ];
      for (final bad in invalidEmails) {
        expect(
          Validators.email(bad),
          isNotNull,
          reason: 'Seharusnya gagal: $bad',
        );
      }
    });
  });

  group('Validators.required & registrationEmail', () {
    test('required menolak null, kosong, atau spasi saja', () {
      expect(Validators.required(null, 'Password'), 'Password wajib diisi.');
      expect(Validators.required('', 'Password'), 'Password wajib diisi.');
      expect(Validators.required('   ', 'Password'), 'Password wajib diisi.');
      expect(Validators.required('ok', 'Password'), isNull);
    });

    test('registrationEmail mengikuti default REQUIRE_CAMPUS_EMAIL=false', () {
      expect(Validators.registrationEmail('umum@gmail.com'), isNull);
      expect(Validators.registrationEmail('user@usu..ac.id'), isNotNull);
    });
  });

  group('Validators.identityNumber', () {
    test('NIM mahasiswa harus 9 digit angka dan subRole dinormalisasi', () {
      expect(Validators.identityNumber('241402053', 'mahasiswa'), isNull);
      expect(Validators.identityNumber('241402053', ' Mahasiswa '), isNull);
      expect(Validators.identityLabel(' MAHASISWA '), 'NIM');
      expect(Validators.identityLength(' Mahasiswa '), 9);
      expect(
        Validators.identityNumber('24140205', 'mahasiswa'),
        'NIM harus 9 digit.',
      );
      expect(
        Validators.identityNumber('24140205a', 'mahasiswa'),
        'NIM hanya boleh berisi angka.',
      );
      expect(Validators.identityNumber('', 'mahasiswa'), 'NIM wajib diisi.');
      expect(Validators.identityNumber(null, 'mahasiswa'), 'NIM wajib diisi.');
    });

    test('NIP dosen/staf harus 18 digit angka', () {
      expect(Validators.identityNumber('198001012005011001', 'dosen'), isNull);
      expect(Validators.identityNumber('198001012005011001', 'staf'), isNull);
      expect(Validators.identityLabel(' Dosen '), 'NIP');
      expect(Validators.identityLength(' STAF '), 18);
      expect(
        Validators.identityNumber('241402053', 'dosen'),
        'NIP harus 18 digit.',
      );
      expect(Validators.identityNumber(null, 'dosen'), 'NIP wajib diisi.');
    });
  });

  group('Validators.password', () {
    test('menerima kombinasi huruf dan angka minimal 8 karakter', () {
      expect(Validators.password('abc12345'), isNull);
    });

    test('menolak password lemah atau null', () {
      expect(Validators.password(null), 'Password wajib diisi.');
      expect(Validators.password(''), 'Password wajib diisi.');
      expect(
        Validators.password('        '),
        'Password harus kombinasi huruf dan angka.',
      );
      expect(Validators.password('ab1'), 'Password minimal 8 karakter.');
      expect(Validators.password('abcdef1'), 'Password minimal 8 karakter.');
      expect(
        Validators.password('abcdefgh'),
        'Password harus kombinasi huruf dan angka.',
      );
      expect(
        Validators.password('12345678'),
        'Password harus kombinasi huruf dan angka.',
      );
    });

    test('konfirmasi password harus sama dan tidak kosong', () {
      expect(Validators.confirmPassword('abc12345', 'abc12345'), isNull);
      expect(
        Validators.confirmPassword(null, 'abc12345'),
        'Konfirmasi password wajib diisi.',
      );
      expect(
        Validators.confirmPassword('', 'abc12345'),
        'Konfirmasi password wajib diisi.',
      );
      expect(
        Validators.confirmPassword('abc12346', 'abc12345'),
        'Konfirmasi password tidak sama.',
      );
    });
  });

  group('Validators.nama', () {
    test('minimal 3 dan maksimal 100 karakter setelah trim', () {
      expect(Validators.nama('Leondo Admiral Purba'), isNull);
      expect(Validators.nama('Ali'), isNull);
      expect(Validators.nama('A' * 100), isNull);
      expect(Validators.nama('A' * 101), 'Nama maksimal 100 karakter.');
      expect(Validators.nama('  Al '), 'Nama minimal 3 karakter.');
      expect(Validators.nama(null), 'Nama wajib diisi.');
      expect(Validators.nama(''), 'Nama wajib diisi.');
    });
  });
}
