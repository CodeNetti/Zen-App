import 'package:flutter_test/flutter_test.dart';
import 'package:casapetzen/constantes.dart';
import 'package:casapetzen/pet_service.dart';
import 'package:casapetzen/voz_comando.dart';

PetInfo _pet(String nome, String tutor, {String tutorId = 't1'}) => PetInfo(
      petId: '${nome}_$tutorId',
      tutorId: tutorId,
      nomePet: nome,
      nomeTutor: tutor,
      foto: '',
      plano: '',
      alimentacao: '3',
      ativo: kAtivo,
      tutorAtivo: kAtivo,
    );

void main() {
  final pets = [
    _pet('Ragnar', 'Rosângela'),
    _pet('Thor', 'Rosângela'),
    _pet('Thor', 'Carlos Silva', tutorId: 't2'),
    _pet('Romeu', 'Ana', tutorId: 't3'),
    _pet('Bob Marley', 'Ana', tutorId: 't3'),
    _pet('Mel', 'Bia', tutorId: 't4'),
  ];

  group('normalizar', () {
    test('tira acento, maiúscula e pontuação', () {
      expect(normalizar('Rosângela, CHEGOU!'), 'rosangela chegou');
      expect(normalizar('Check-in'), 'check in');
    });
  });

  group('interpretarComando', () {
    test('check-in simples', () {
      final c = interpretarComando('Ragnar chegou', pets);
      expect(c.acao, AcaoVoz.checkIn);
      expect(c.pet?.nomePet, 'Ragnar');
    });

    test('tolera erro do reconhecimento (Ragná)', () {
      final c = interpretarComando('ragná entrou', pets);
      expect(c.pet?.nomePet, 'Ragnar');
      expect(c.acao, AcaoVoz.checkIn);
    });

    test('check-out', () {
      expect(interpretarComando('Mel foi embora', pets).acao, AcaoVoz.checkOut);
      expect(interpretarComando('check-out do Ragnar', pets).acao,
          AcaoVoz.checkOut);
    });

    test('"não comeu" não vira "comeu"', () {
      final c = interpretarComando('Ragnar não comeu a janta', pets);
      expect(c.acao, AcaoVoz.refeicao);
      expect(c.statusRefeicao, '2');
      expect(c.refeicao, kRefeicaoJanta);
    });

    test('refeição parcial no almoço', () {
      final c = interpretarComando('Mel comeu metade do almoço', pets);
      expect(c.statusRefeicao, '3');
      expect(c.refeicao, kRefeicaoAlmoco);
    });

    test('"comeu" não confunde com o pet Romeu', () {
      final c = interpretarComando('Ragnar comeu', pets);
      expect(c.pet?.nomePet, 'Ragnar');
      expect(c.statusRefeicao, '1');
    });

    test('homônimos: sem tutor pergunta, com tutor resolve', () {
      expect(interpretarComando('Thor chegou', pets).candidatos.length, 2);
      final c = interpretarComando('Thor do Carlos chegou', pets);
      expect(c.pet?.nomeTutor, 'Carlos Silva');
    });

    test('nome composto pelo primeiro nome', () {
      expect(interpretarComando('Bob chegou', pets).pet?.nomePet, 'Bob Marley');
    });

    test('sem ação abre o pet; sem pet não acha nada', () {
      final c = interpretarComando('Mel', pets);
      expect(c.acao, isNull);
      expect(c.pet?.nomePet, 'Mel');
      expect(interpretarComando('Totó chegou', pets).candidatos, isEmpty);
    });
  });

  test('refeições do pet pelo código de alimentação', () {
    expect(refeicoesDoPet('1'), [kRefeicaoAlmoco]);
    expect(refeicoesDoPet('2'), [kRefeicaoJanta]);
    expect(refeicoesDoPet('3'), [kRefeicaoAlmoco, kRefeicaoJanta]);
    expect(refeicoesDoPet('4'), isEmpty);
  });

  group('pet com mais de um tutor (casal)', () {
    final carmel = PetInfo(
      petId: 'c1',
      tutorId: 'rodrigo',
      nomePet: 'Carmel',
      nomeTutor: 'Rodrigo Teste',
      foto: '',
      plano: '',
      alimentacao: '3',
      ativo: kAtivo,
      tutorAtivo: kAtivo,
      outrosTutores: const [
        TutorExtra(tutorId: 'ana', nome: 'Ana Exemplo', telefone: '(11) 9999-0000'),
      ],
    );
    final outraCarmel = _pet('Carmel', 'Paula Souza', tutorId: 'paula');

    test('mostra os dois tutores e pertence aos dois', () {
      expect(carmel.tutoresTexto, 'Rodrigo Teste e Ana Exemplo');
      expect(carmel.pertenceA('ana'), isTrue);
      expect(carmel.pertenceA('rodrigo'), isTrue);
      expect(carmel.pertenceA('paula'), isFalse);
      expect(carmel.telefones, ['(11) 9999-0000']);
    });

    test('voz desempata pelo nome de qualquer um dos tutores', () {
      final lista = [carmel, outraCarmel];
      expect(interpretarComando('Carmel da Ana chegou', lista).pet, carmel);
      expect(interpretarComando('Carmel do Rodrigo chegou', lista).pet, carmel);
      expect(interpretarComando('Carmel da Paula chegou', lista).pet, outraCarmel);
    });
  });
}
